import { whenTabVisible } from 'dashboard/composables/whenTabVisible';
import * as MutationHelpers from 'shared/helpers/vuex/mutationHelpers';
import types from '../mutation-types';
import LabelsAPI from '../../api/labels';
import AnalyticsHelper from '../../helper/AnalyticsHelper';
import { LABEL_EVENTS } from '../../helper/AnalyticsHelper/events';

export const SIDEBAR_LABEL_COUNTS_MUTATION = 'SET_SIDEBAR_LABEL_COUNTS';

const SIDEBAR_LABEL_COLOR = Object.freeze({
  budget: '#f59e0b',
  caioAttention: '#1e3a8a',
  contractIssuance: '#7c3aed',
  closedClients: '#16a34a',
  finalized: '#dc2626',
});

export const normalizeSidebarLabel = value =>
  String(value || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .replace(/[^a-z0-9]/g, '');

export const SIDEBAR_LABEL_DEFINITIONS = Object.freeze([
  Object.freeze({
    key: 'budget',
    fallbackTitle: 'kelvin',
    aliases: Object.freeze(['kelvin', 'kelvin-caio']),
    color: SIDEBAR_LABEL_COLOR.budget,
  }),
  Object.freeze({
    key: 'caioAttention',
    fallbackTitle: 'caio-atencao',
    aliases: Object.freeze(['caio-atencao']),
    color: SIDEBAR_LABEL_COLOR.caioAttention,
  }),
  Object.freeze({
    key: 'contractIssuance',
    fallbackTitle: 'emitir-contrato',
    aliases: Object.freeze(['emitir-contrato']),
    color: SIDEBAR_LABEL_COLOR.contractIssuance,
  }),
  Object.freeze({
    key: 'closedClients',
    fallbackTitle: 'clientes-fechados',
    aliases: Object.freeze(['clientes-fechados']),
    color: SIDEBAR_LABEL_COLOR.closedClients,
  }),
  Object.freeze({
    key: 'finalized',
    fallbackTitle: 'finalizados',
    aliases: Object.freeze(['finalizados']),
    color: SIDEBAR_LABEL_COLOR.finalized,
  }),
]);

export const isSidebarLabelTitle = (value, key) => {
  const definition = SIDEBAR_LABEL_DEFINITIONS.find(item => item.key === key);
  return Boolean(
    definition?.aliases.some(
      alias => normalizeSidebarLabel(alias) === normalizeSidebarLabel(value)
    )
  );
};

export const findSidebarLabel = (records, definition) => {
  const aliases = definition?.aliases || [];
  const normalizedAliases = aliases.map(normalizeSidebarLabel);

  return (Array.isArray(records) ? records : []).find(record =>
    normalizedAliases.includes(normalizeSidebarLabel(record.title))
  );
};

const normalizeCount = value => {
  const count = Number(value);
  return Number.isFinite(count) && count > 0 ? count : 0;
};

export const buildSidebarLabelCounts = records =>
  Object.fromEntries(
    SIDEBAR_LABEL_DEFINITIONS.map(definition => [
      definition.key,
      normalizeCount(
        findSidebarLabel(records, definition)?.conversations_count
      ),
    ])
  );

let labelsRequestId = 0;
let committedRequestId = 0;
// When each network read still running began. Reads in flight are shared
// (coalescedGet), so a new one may bring the answer of the oldest of them.
const runningSince = new Map();
let countsChangedAt = 0;
// The last forced `get`: when it began and when it landed.
let forcedRead = null;
// The sidebar asks for counts a second after the catalog lands.
const FORCED_READ_FRESH_MS = 3000;

// Something may have changed the counts: what was read before is old.
export const markLabelCountsChanged = () => {
  countsChangedAt = Date.now();
  forcedRead = null;
};

const readFromNetwork = async () => {
  labelsRequestId += 1;
  const requestId = labelsRequestId;
  const startedAt = Math.min(Date.now(), ...runningSince.values());
  runningSince.set(requestId, startedAt);
  try {
    const response = await LabelsAPI.get(false);
    const records = [...response.data.payload].sort((a, b) =>
      a.title.localeCompare(b.title)
    );
    return { requestId, startedAt, records };
  } finally {
    runningSince.delete(requestId);
  }
};

// A late answer never overwrites a newer one already on screen.
const commitLabels = (commit, { requestId, records }) => {
  if (requestId < committedRequestId) return;
  committedRequestId = requestId;
  commit(types.SET_LABELS, records);
  commit(SIDEBAR_LABEL_COUNTS_MUTATION, buildSidebarLabelCounts(records));
};

const sameValue = (a, b) =>
  a === b ||
  (a !== null &&
    b !== null &&
    typeof a === 'object' &&
    typeof b === 'object' &&
    JSON.stringify(a) === JSON.stringify(b));

const updateInPlace = (target, source) => {
  Object.keys(target).forEach(key => {
    if (!(key in source)) delete target[key];
  });
  Object.keys(source).forEach(key => {
    if (!sameValue(target[key], source[key])) target[key] = source[key];
  });
};

export const state = {
  records: [],
  sidebarLabelCounts: {},
  uiFlags: {
    isFetching: false,
    isFetchingItem: false,
    isCreating: false,
    isDeleting: false,
  },
};

export const getters = {
  getLabels(_state) {
    return _state.records;
  },
  getUIFlags(_state) {
    return _state.uiFlags;
  },
  getLabelsOnSidebar(_state) {
    return _state.records
      .filter(record => record.show_on_sidebar)
      .sort((a, b) => a.title.localeCompare(b.title));
  },
  getLabelById: _state => id => {
    return _state.records.find(record => record.id === Number(id)) || {};
  },
  getSidebarLabelCount: _state => key => {
    const definition = SIDEBAR_LABEL_DEFINITIONS.find(item => item.key === key);
    if (definition && !findSidebarLabel(_state.records, definition)) return 0;

    return normalizeCount(_state.sidebarLabelCounts?.[key]);
  },
  getSidebarLabelCounts(_state) {
    return _state.sidebarLabelCounts;
  },
};

export const actions = {
  revalidate: async function revalidate({ commit }, { newKey }) {
    try {
      const isExistingKeyValid = await LabelsAPI.validateCacheKey(newKey);
      if (!isExistingKeyValid) {
        const response = await LabelsAPI.refetchAndCommit(newKey);
        markLabelCountsChanged();
        commit(types.SET_LABELS, response.data.payload);
      }
    } catch (error) {
      // Ignore error
    }
  },

  get: async function getLabels({ commit }, { forceNetwork = false } = {}) {
    commit(types.SET_LABEL_UI_FLAG, { isFetching: true });
    try {
      if (forceNetwork) {
        const read = await readFromNetwork();
        commitLabels(commit, read);
        if (read.startedAt > countsChangedAt) {
          forcedRead = { landedAt: Date.now() };
        }
        return;
      }
      const response = await LabelsAPI.get(true);
      const sortedLabels = response.data.payload.sort((a, b) =>
        a.title.localeCompare(b.title)
      );
      commit(types.SET_LABELS, sortedLabels);
    } catch (error) {
      // Ignore error
    } finally {
      commit(types.SET_LABEL_UI_FLAG, { isFetching: false });
    }
  },

  getSidebarCounts: async function getSidebarCounts({ commit, dispatch }) {
    if (document.hidden) {
      whenTabVisible('sidebar-label-counts', () =>
        dispatch('getSidebarCounts')
      );
      return;
    }
    // Opening the chat: `get` has just brought these same counts.
    const landedAt = forcedRead?.landedAt;
    forcedRead = null;
    if (landedAt && Date.now() - landedAt < FORCED_READ_FRESH_MS) return;

    const askedAt = Date.now();
    try {
      let read = await readFromNetwork();
      commitLabels(commit, read);
      // It shared a read that began before the change it was asked for.
      if (read.startedAt < countsChangedAt && countsChangedAt <= askedAt) {
        read = await readFromNetwork();
        commitLabels(commit, read);
      }
    } catch (error) {
      // Keep the last known counts when the authoritative refresh fails.
    }
  },

  create: async function createLabels({ commit }, cannedObj) {
    commit(types.SET_LABEL_UI_FLAG, { isCreating: true });
    try {
      const response = await LabelsAPI.create(cannedObj);
      AnalyticsHelper.track(LABEL_EVENTS.CREATE);
      markLabelCountsChanged();
      commit(types.ADD_LABEL, response.data);
    } catch (error) {
      const errorMessage = error?.response?.data?.message;
      throw new Error(errorMessage);
    } finally {
      commit(types.SET_LABEL_UI_FLAG, { isCreating: false });
    }
  },

  update: async function updateLabels({ commit }, { id, ...updateObj }) {
    commit(types.SET_LABEL_UI_FLAG, { isUpdating: true });
    try {
      const response = await LabelsAPI.update(id, updateObj);
      AnalyticsHelper.track(LABEL_EVENTS.UPDATE);
      markLabelCountsChanged();
      commit(types.EDIT_LABEL, response.data);
    } catch (error) {
      throw new Error(error);
    } finally {
      commit(types.SET_LABEL_UI_FLAG, { isUpdating: false });
    }
  },

  delete: async function deleteLabels({ commit }, id) {
    commit(types.SET_LABEL_UI_FLAG, { isDeleting: true });
    try {
      await LabelsAPI.delete(id);
      AnalyticsHelper.track(LABEL_EVENTS.DELETED);
      markLabelCountsChanged();
      commit(types.DELETE_LABEL, id);
    } catch (error) {
      throw new Error(error);
    } finally {
      commit(types.SET_LABEL_UI_FLAG, { isDeleting: false });
    }
  },
};

export const mutations = {
  [types.SET_LABEL_UI_FLAG](_state, data) {
    _state.uiFlags = {
      ..._state.uiFlags,
      ...data,
    };
  },

  // Counts are read again after every conversation event. With the same labels
  // in the same order only the values that changed are written, so the cards
  // and bubbles that read titles and colours are not drawn again.
  [types.SET_LABELS](_state, records) {
    const isSameCatalog =
      records.length > 0 &&
      records.length === _state.records.length &&
      records.every(({ id }, index) => id === _state.records[index].id);
    if (!isSameCatalog) {
      MutationHelpers.set(_state, records);
      return;
    }
    records.forEach((record, index) =>
      updateInPlace(_state.records[index], record)
    );
  },
  [types.ADD_LABEL]: MutationHelpers.create,
  [types.EDIT_LABEL]: MutationHelpers.update,
  [types.DELETE_LABEL]: MutationHelpers.destroy,
  [SIDEBAR_LABEL_COUNTS_MUTATION](_state, counts) {
    if (sameValue(_state.sidebarLabelCounts, counts)) return;
    _state.sidebarLabelCounts = counts;
  },
};

export default {
  namespaced: true,
  state,
  getters,
  actions,
  mutations,
};
