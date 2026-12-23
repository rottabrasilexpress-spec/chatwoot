import ConversationApi from 'dashboard/api/conversations';
import types from 'dashboard/store/mutation-types';
import { emitter } from 'shared/helpers/mitt';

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
// The switch moves as soon as the agent acts (a click, a message sent from
// this chat). While the automation catches up, reads that still show the old
// state are ignored for this long; later reads reconcile it.
export const EXPECTED_HOLD_MS = 12000;
// A message takes longer than a click: WhatsApp has to echo it to the
// automation first. Past this, a read that still disagrees means it failed.
// Shorter than the last read above, which then gives the verdict.
export const MESSAGE_HOLD_MS = 34000;
// Once a read agrees, a real change made elsewhere should show soon.
const SETTLE_MS = 6000;
// A verdict that comes much later (the tab was hidden) changes the switch
// without a warning about something the agent no longer remembers.
const WARN_WITHIN_MS = 120000;
// Messages older than this only bring news (delivered, read), not a change.
const RECENT_MESSAGE_MS = 60000;
// A failed read keeps the last known position and tries again soon.
export const RETRY_DELAY_MS = 4000;
const MAX_RETRIES = 3;
const KNOWN_STATES = ['active', 'blocked'];
// "att, Rotta" turns the assistant back on, anywhere in the message; any other
// message sent by an agent pauses it. Same rule as the automation, node "É att,
// rotta?": change both together.
const RESUME_COMMAND = /\batt\s*[,;:-]?\s*rott?a\b/i;
export const turnsAiOn = content =>
  RESUME_COMMAND.test(
    String(content || '')
      // The editor saves Shift+Enter as a backslash before the line break.
      .replace(/\\\r?\n/g, '\n')
      .normalize('NFD')
      .replace(/[\u0300-\u036f]/g, '')
  );

const state = {
  records: {},
  subscribers: {},
  busy: {},
  expected: {},
  clickedAt: {},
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
  // Marks the status as old without hiding it: the switch keeps its last known
  // position (never a "?" flash) and is read again when it is shown.
  INVALIDATE_STATUS(currentState, conversationId) {
    const record = currentState.records[conversationId];
    if (!record) return;
    record.fetchedAt = 0;
    record.isFetching = false;
    record.requestId += 1;
  },
  SET_LOADING(currentState, { conversationIds, clear }) {
    conversationIds.forEach(id => {
      const previous = currentState.records[id];
      currentState.records[id] = {
        state: clear ? 'unknown' : previous?.state || 'unknown',
        // Still clickable while it is read again.
        toggleable: clear ? false : previous?.toggleable === true,
        fetchedAt: previous?.fetchedAt || 0,
        isFetching: true,
        requestId: (previous?.requestId || 0) + 1,
      };
    });
  },
  SET_BUSY(currentState, { conversationId, busy }) {
    if (busy) {
      currentState.busy[conversationId] = true;
      currentState.clickedAt[conversationId] = Date.now();
    } else delete currentState.busy[conversationId];
  },
  // Shows a state right away (optimistic). With `until`, reads that still
  // disagree are ignored until then; without it, the hold is dropped. With
  // `byMessage`, nobody waits for an answer: the reads give the verdict.
  SET_EXPECTED(
    currentState,
    { conversationId, status, until, byMessage = false }
  ) {
    const previous = currentState.records[conversationId];
    currentState.records[conversationId] = {
      state: status,
      toggleable: previous?.toggleable ?? true,
      fetchedAt: Date.now(),
      isFetching: false,
      requestId: (previous?.requestId || 0) + 1,
    };
    if (until) {
      currentState.expected[conversationId] = {
        state: status,
        until,
        byMessage,
        before: previous?.state,
        confirmed: false,
      };
    } else delete currentState.expected[conversationId];
  },
  // A state confirmed by a change: newer than any read already in flight.
  SET_CONFIRMED(currentState, { conversationId, status }) {
    delete currentState.expected[conversationId];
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
    const record = currentState.records[conversationId];
    if (record?.requestId !== requestId) return;

    const expected = currentState.expected[conversationId];
    if (expected?.byMessage && status === expected.state) {
      if (!expected.confirmed) {
        expected.confirmed = true;
        expected.until = Math.min(expected.until, Date.now() + SETTLE_MS);
      }
    }
    if (expected && Date.now() >= expected.until) {
      // Without an answer there is no verdict yet: `fetchBatch` tries again.
      if (status !== 'unknown' || !expected.byMessage) {
        delete currentState.expected[conversationId];
      }
    } else if (expected && status !== expected.state) {
      // The automation has not caught up yet: keep what the agent did.
      record.isFetching = false;
      record.fetchedAt = 0;
      return;
    }
    if (status === 'unknown' && KNOWN_STATES.includes(record.state)) {
      // A failed or empty read never hides a state already known.
      record.isFetching = false;
      record.fetchedAt = 0;
      return;
    }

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
const retryCounts = new Map();
let batchTimer;

// The agent acted and the automation did not follow: the only time the switch
// speaks up about a message.
const warn = (rootGetters, conversationId, key) => {
  const name = rootGetters
    ?.getConversationById?.(Number(conversationId))
    ?.meta?.sender?.name?.trim();
  emitter.emit('newToastMessage', {
    message: `CONVERSATION.AI_STATUS.${key}`,
    action: {
      usei18n: true,
      params: { name: name || `#${conversationId}` },
      variant: 'danger',
      duration: 8000,
    },
  });
};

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

    const previousState = currentState.records[id]?.state || 'unknown';
    commit('SET_BUSY', { conversationId: id, busy: true });
    // The switch moves now; it only goes back if the change fails.
    commit('SET_EXPECTED', {
      conversationId: id,
      status: desired,
      until: Date.now() + EXPECTED_HOLD_MS,
    });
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
    } catch (error) {
      commit('SET_EXPECTED', { conversationId: id, status: previousState });
      throw error;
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
  async fetchBatch(
    { commit, dispatch, state: currentState, rootGetters },
    conversationIds
  ) {
    // What a message should have changed by now, and no read has shown yet.
    const overdue = new Map(
      conversationIds
        .map(id => [id, currentState.expected[id]])
        .filter(
          ([, expected]) =>
            expected?.byMessage &&
            !expected.confirmed &&
            Date.now() >= expected.until
        )
    );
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
    // Reads that did not land (n8n slow or offline) are tried again a few
    // times while the switch is on screen; it keeps its last position meanwhile.
    conversationIds.forEach(conversationId => {
      const record = currentState.records[conversationId];
      const expected = currentState.expected[conversationId];
      const late = overdue.get(conversationId);
      const fresh = late && Date.now() - late.until < WARN_WITHIN_MS;
      if (fresh && !expected && record?.state !== late.state) {
        warn(
          rootGetters,
          conversationId,
          late.state === 'active' ? 'NOT_TURNED_ON' : 'NOT_TURNED_OFF'
        );
      }
      const failed =
        record &&
        !(expected && Date.now() < expected.until) &&
        record.fetchedAt === 0;
      if (!failed) {
        retryCounts.delete(conversationId);
        return;
      }
      const tries = retryCounts.get(conversationId) || 0;
      if (tries >= MAX_RETRIES) {
        retryCounts.delete(conversationId);
        if (late && expected && KNOWN_STATES.includes(late.before)) {
          commit('SET_EXPECTED', { conversationId, status: late.before });
          if (fresh && late.before !== late.state) {
            warn(rootGetters, conversationId, 'NOT_CONFIRMED');
          }
        }
        return;
      }
      retryCounts.set(conversationId, tries + 1);
      setTimeout(() => {
        if (!document.hidden && currentState.subscribers[conversationId]) {
          dispatch('refresh', conversationId);
        }
      }, RETRY_DELAY_MS);
    });
  },
};

// Isabela writes through the same user as the team; how the message left
// WhatsApp tells them apart (see `author` in copilot/snapshot.rb).
const isFromPerson = message => {
  const from = message.content_attributes || {};
  if (from.uazapi_track_source) {
    return from.uazapi_track_source === 'chatwoot-human';
  }
  return from.uazapi_from_me === true && !from.uazapi_was_sent_by_api;
};

const MAX_REMEMBERED_MESSAGES = 200;

export const conversationAiStatusPlugin = store => {
  const refreshTimers = new Map();
  // What each message sent by a person did to the switch, by message id.
  const effects = new Map();
  const remember = (key, effect) => {
    if (!key) return;
    effects.set(String(key), effect);
    if (effects.size > MAX_REMEMBERED_MESSAGES) {
      effects.delete(effects.keys().next().value);
    }
  };

  const applyMessage = message => {
    const id = String(message.conversation_id);
    const { records, busy } = store.state.conversationAiStatus;
    const record = records[id];
    if (
      !record?.toggleable ||
      !KNOWN_STATES.includes(record.state) ||
      busy[id]
    ) {
      return { id };
    }
    const desired = turnsAiOn(message.content) ? 'active' : 'blocked';
    const effect = { id, desired, before: record.state };
    store.commit('conversationAiStatus/SET_EXPECTED', {
      conversationId: id,
      status: desired,
      until: Date.now() + MESSAGE_HOLD_MS,
      byMessage: true,
    });
    return effect;
  };

  // The message never left: the automation will not hear about it.
  const undoMessage = ({ id, desired, before }) => {
    const expected = store.state.conversationAiStatus.expected[id];
    if (!expected?.byMessage || expected.state !== desired) return;
    store.commit('conversationAiStatus/SET_EXPECTED', {
      conversationId: id,
      status: before,
    });
    if (before !== desired) warn(store.getters, id, 'MESSAGE_NOT_SENT');
  };

  // A message sent by a person pauses the assistant ("att, Rotta" turns it
  // on). The switch shows it at once; the reads below confirm it later.
  const followMessage = message => {
    if (
      message?.message_type !== 1 ||
      message.private ||
      !message.conversation_id
    ) {
      return;
    }
    const { id: messageId, echo_id: echoId, status } = message;
    if (status === 'progress') {
      remember(echoId || messageId, applyMessage(message));
      return;
    }
    const known = effects.get(String(messageId)) || effects.get(String(echoId));
    if (known) {
      remember(messageId, known);
      if (status === 'failed' && known.desired && !known.undone) {
        known.undone = true;
        undoMessage(known);
      }
      return;
    }
    // Sent by a colleague, from another tab or from the phone.
    const sentAt = Number(message.created_at) * 1000;
    const clickedAt =
      store.state.conversationAiStatus.clickedAt[message.conversation_id] || 0;
    if (
      status === 'failed' ||
      !isFromPerson(message) ||
      !(Math.abs(Date.now() - sentAt) < RECENT_MESSAGE_MS) ||
      sentAt + 1000 <= clickedAt
    ) {
      return;
    }
    remember(messageId, applyMessage(message));
  };

  store.subscribe(mutation => {
    const payload = mutation.payload;
    if (mutation.type === types.ADD_MESSAGE) followMessage(payload);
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
