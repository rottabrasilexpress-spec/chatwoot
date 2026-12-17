import ConversationApi from 'dashboard/api/conversations';
import types from 'dashboard/store/mutation-types';

const STATUS_TTL_MS = 20000;
const BATCH_SIZE = 100;
const BATCH_DELAY_MS = 40;
// A message changes the pause only after WhatsApp echoes it to the automation
// (any human message pauses the AI, "att, Rotta" turns it back on), which
// takes from a second to several seconds: read again a few times, keeping the
// switch as it is meanwhile.
export const MESSAGE_REFRESH_DELAYS_MS = [1500, 4000, 9000, 18000, 35000];
// After a change is confirmed the switch stays locked a moment, so a double
// click or a click on another copy of the switch cannot flip it straight back.
export const CHANGE_COOLDOWN_MS = 1500;

const state = {
  records: {},
  subscribers: {},
  busy: {},
};

const newRequestId = () => {
  if (window.crypto?.randomUUID) return window.crypto.randomUUID();
  const bytes = new Uint8Array(16);
  window.crypto.getRandomValues(bytes);
  return Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('');
};

export const mutations = {
  ADD_SUBSCRIBER(currentState, conversationId) {
    const id = String(conversationId);
    currentState.subscribers[id] = (currentState.subscribers[id] || 0) + 1;
  },
  REMOVE_SUBSCRIBER(currentState, conversationId) {
    const id = String(conversationId);
    const remaining = (currentState.subscribers[id] || 0) - 1;
    if (remaining > 0) currentState.subscribers[id] = remaining;
    else delete currentState.subscribers[id];
  },
  INVALIDATE_STATUS(currentState, conversationId) {
    const record = currentState.records[conversationId];
    if (!record) return;
    record.state = 'unknown';
    record.fetchedAt = 0;
    record.isFetching = false;
    record.requestId += 1;
  },
  SET_LOADING(currentState, { conversationIds, clear }) {
    conversationIds.forEach(id => {
      const previous = currentState.records[id];
      currentState.records[id] = {
        state: clear ? 'unknown' : previous?.state || 'unknown',
        fetchedAt: previous?.fetchedAt || 0,
        isFetching: true,
        requestId: (previous?.requestId || 0) + 1,
      };
    });
  },
  SET_BUSY(currentState, { conversationId, busy }) {
    if (busy) currentState.busy[conversationId] = true;
    else delete currentState.busy[conversationId];
  },
  // A state confirmed by a change: newer than any read already in flight.
  SET_CONFIRMED(currentState, { conversationId, status }) {
    const previous = currentState.records[conversationId];
    currentState.records[conversationId] = {
      state: status,
      toggleable: true,
      fetchedAt: Date.now(),
      isFetching: false,
      requestId: (previous?.requestId || 0) + 1,
    };
  },
  SET_STATUS(
    currentState,
    { conversationId, status, requestId, toggleable = false }
  ) {
    if (currentState.records[conversationId]?.requestId !== requestId) return;

    currentState.records[conversationId] = {
      state: status,
      toggleable,
      fetchedAt: Date.now(),
      isFetching: false,
      requestId,
    };
  },
};

export const getters = {
  getStatus: currentState => conversationId =>
    currentState.records[String(conversationId)] || { state: 'unknown' },
  isBusy: currentState => conversationId =>
    Boolean(currentState.busy[String(conversationId)]),
};

let queuedConversationIds = new Set();
let batchTimer;

const scheduleBatch = dispatch => {
  if (batchTimer) return;

  batchTimer = setTimeout(() => {
    batchTimer = null;
    const conversationIds = Array.from(queuedConversationIds).slice(
      0,
      BATCH_SIZE
    );
    conversationIds.forEach(id => queuedConversationIds.delete(id));
    if (conversationIds.length) {
      dispatch('fetchBatch', conversationIds);
    }
    if (queuedConversationIds.size) scheduleBatch(dispatch);
  }, BATCH_DELAY_MS);
};

const queueConversation = (
  { state: currentState, commit, dispatch },
  id,
  force,
  clear = force
) => {
  const conversationId = String(id || '');
  if (!/^\d+$/.test(conversationId)) return;

  const previous = currentState.records[conversationId];
  if (!force && previous?.isFetching) return;
  if (
    !force &&
    previous?.fetchedAt &&
    Date.now() - previous.fetchedAt < STATUS_TTL_MS
  ) {
    return;
  }

  commit('SET_LOADING', { conversationIds: [conversationId], clear });
  queuedConversationIds.add(conversationId);
  scheduleBatch(dispatch);
};

export const actions = {
  subscribe({ commit }, conversationId) {
    commit('ADD_SUBSCRIBER', conversationId);
  },
  unsubscribe({ commit, state: currentState }, conversationId) {
    commit('REMOVE_SUBSCRIBER', conversationId);
    const id = String(conversationId);
    if (!currentState.subscribers[id] && queuedConversationIds.delete(id)) {
      commit('INVALIDATE_STATUS', id);
    }
  },
  ensure({ state: currentState, commit, dispatch }, conversationId) {
    queueConversation(
      { state: currentState, commit, dispatch },
      conversationId,
      false
    );
  },
  // Turns the assistant on ('active') or off ('blocked') for one client.
  // Only one change per conversation at a time, shared by every copy of the
  // switch (list, header, profile); resolves with the confirmed state, or
  // { ignored: true } when a change is already running.
  async setState(
    { state: currentState, commit, dispatch },
    { conversationId, desired }
  ) {
    const id = String(conversationId || '');
    if (!/^\d+$/.test(id) || !['active', 'blocked'].includes(desired)) {
      throw new Error('invalid');
    }
    if (currentState.busy[id]) return { ignored: true };

    commit('SET_BUSY', { conversationId: id, busy: true });
    let confirmed = false;
    try {
      const { data = {} } = await ConversationApi.setAiPause(id, {
        state: desired,
        requestId: newRequestId(),
      });
      if (!['active', 'blocked'].includes(data.state)) {
        throw new Error('unconfirmed');
      }
      commit('SET_CONFIRMED', { conversationId: id, status: data.state });
      confirmed = true;
      // The pause belongs to the client's phone: other conversations of the
      // same client on screen change with it, so they are read again (one
      // batched request).
      Object.keys(currentState.subscribers)
        .filter(otherId => otherId !== id)
        .forEach(otherId =>
          queueConversation(
            { state: currentState, commit, dispatch },
            otherId,
            true,
            false
          )
        );
      return { state: data.state };
    } finally {
      const release = () =>
        commit('SET_BUSY', { conversationId: id, busy: false });
      if (confirmed) setTimeout(release, CHANGE_COOLDOWN_MS);
      else release();
    }
  },
  // Reads again without blanking the switch (no "?" flash while it loads).
  refresh({ state: currentState, commit, dispatch }, conversationId) {
    queueConversation(
      { state: currentState, commit, dispatch },
      conversationId,
      true,
      false
    );
  },
  async fetchBatch({ commit, state: currentState }, conversationIds) {
    const requestIds = new Map(
      conversationIds.map(id => [id, currentState.records[id]?.requestId])
    );
    try {
      const { data = {} } =
        await ConversationApi.getAiStatuses(conversationIds);
      const statuses = new Map(
        (data.statuses || []).map(item => [
          String(item.conversation_id),
          {
            state: ['active', 'blocked'].includes(item.state)
              ? item.state
              : 'unknown',
            toggleable: item.toggleable === true,
          },
        ])
      );

      conversationIds.forEach(conversationId => {
        const found = statuses.get(conversationId);
        commit('SET_STATUS', {
          conversationId,
          status: found?.state || 'unknown',
          toggleable: Boolean(found?.toggleable),
          requestId: requestIds.get(conversationId),
        });
      });
    } catch (error) {
      conversationIds.forEach(conversationId => {
        commit('SET_STATUS', {
          conversationId,
          status: 'unknown',
          requestId: requestIds.get(conversationId),
        });
      });
    }
  },
};

export const conversationAiStatusPlugin = store => {
  const refreshTimers = new Map();

  store.subscribe(mutation => {
    const payload = mutation.payload;
    let conversationId;
    // An activity note ("Fulano ligou a IA") changes nothing on WhatsApp.
    if (mutation.type === types.ADD_MESSAGE && payload?.message_type !== 2) {
      conversationId = payload?.conversation_id;
    } else if (
      mutation.type === types.UPDATE_CONVERSATION &&
      payload?.last_non_activity_message
    ) {
      conversationId = payload.id;
    }

    if (!conversationId) return;
    const id = String(conversationId);
    if (document.hidden || !store.state.conversationAiStatus.subscribers[id]) {
      store.commit('conversationAiStatus/INVALIDATE_STATUS', id);
      return;
    }
    (refreshTimers.get(id) || []).forEach(clearTimeout);
    refreshTimers.set(
      id,
      MESSAGE_REFRESH_DELAYS_MS.map((delay, index) =>
        setTimeout(() => {
          if (index === MESSAGE_REFRESH_DELAYS_MS.length - 1) {
            refreshTimers.delete(id);
          }
          if (
            !document.hidden &&
            store.state.conversationAiStatus.subscribers[id]
          ) {
            store.dispatch('conversationAiStatus/refresh', id);
          } else {
            store.commit('conversationAiStatus/INVALIDATE_STATUS', id);
          }
        }, delay)
      )
    );
  });
};

export default {
  namespaced: true,
  state,
  getters,
  mutations,
  actions,
};
