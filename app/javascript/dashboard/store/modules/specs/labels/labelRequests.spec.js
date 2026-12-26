import {
  actions,
  mutations,
  markLabelCountsChanged,
  SIDEBAR_LABEL_COUNTS_MUTATION,
} from '../../labels';
import LabelsAPI from 'dashboard/api/labels';
import types from '../../../mutation-types';

const kelvin = count => ({
  id: 1,
  title: 'kelvin',
  color: '#f59e0b',
  conversations_count: count,
});
const answer = count => ({ data: { payload: [kelvin(count)] } });
const setHidden = hidden => {
  Object.defineProperty(document, 'hidden', {
    configurable: true,
    get: () => hidden,
  });
  document.dispatchEvent(new Event('visibilitychange'));
};

describe('labels requests', () => {
  let request;
  let commit;

  beforeEach(() => {
    vi.useFakeTimers();
    vi.setSystemTime(new Date('2026-12-26T12:00:00Z'));
    markLabelCountsChanged();
    vi.advanceTimersByTime(10);
    request = vi.spyOn(LabelsAPI, 'get').mockResolvedValue(answer(3));
    commit = vi.fn();
  });

  afterEach(() => {
    vi.useRealTimers();
    vi.restoreAllMocks();
    delete document.hidden;
  });

  it('opens the chat with one request for the catalog and the counts', async () => {
    await actions.get({ commit }, { forceNetwork: true });
    expect(commit).toHaveBeenCalledWith(
      SIDEBAR_LABEL_COUNTS_MUTATION,
      expect.objectContaining({ budget: 3 })
    );
    vi.advanceTimersByTime(1000);
    await actions.getSidebarCounts({ commit });
    expect(request).toHaveBeenCalledTimes(1);

    // Only that first one is skipped.
    await actions.getSidebarCounts({ commit });
    expect(request).toHaveBeenCalledTimes(2);
  });

  it('asks again when something changed after the catalog landed', async () => {
    await actions.get({ commit }, { forceNetwork: true });
    vi.advanceTimersByTime(500);
    markLabelCountsChanged();
    await actions.getSidebarCounts({ commit });
    expect(request).toHaveBeenCalledTimes(2);
  });

  it('asks again when the catalog read began before the change', async () => {
    let land;
    request.mockReturnValueOnce(
      new Promise(resolve => {
        land = resolve;
      })
    );
    const first = actions.get({ commit }, { forceNetwork: true });
    vi.advanceTimersByTime(100);
    markLabelCountsChanged();
    land(answer(3));
    await first;
    await actions.getSidebarCounts({ commit });
    expect(request).toHaveBeenCalledTimes(2);
  });

  it('never lets a late answer replace a newer one', async () => {
    let land;
    request.mockReturnValueOnce(
      new Promise(resolve => {
        land = resolve;
      })
    );
    const late = actions.get({ commit }, { forceNetwork: true });
    request.mockResolvedValueOnce(answer(5));
    await actions.getSidebarCounts({ commit });
    land(answer(1));
    await late;
    const counts = commit.mock.calls
      .filter(([type]) => type === SIDEBAR_LABEL_COUNTS_MUTATION)
      .map(([, { budget }]) => budget);
    expect(counts).toEqual([5]);
  });

  it('waits while the tab is hidden and asks once when it is shown', () => {
    const dispatch = vi.fn();
    setHidden(true);
    actions.getSidebarCounts({ commit, dispatch });
    actions.getSidebarCounts({ commit, dispatch });
    expect(request).not.toHaveBeenCalled();
    setHidden(false);
    expect(dispatch).toHaveBeenCalledTimes(1);
    expect(dispatch).toHaveBeenCalledWith('getSidebarCounts');
  });

  it('writes only the new counts when the labels are the same', () => {
    const state = { records: [kelvin(1)] };
    const { records } = state;
    const [record] = records;
    mutations[types.SET_LABELS](state, [kelvin(2)]);
    expect(state.records).toBe(records);
    expect(state.records[0]).toBe(record);
    expect(record.conversations_count).toBe(2);
  });

  it('replaces the list when a label is added or removed', () => {
    const state = { records: [kelvin(1)] };
    const next = [kelvin(1), { id: 2, title: 'novo' }];
    mutations[types.SET_LABELS](state, next);
    expect(state.records).toEqual(next);
    mutations[types.SET_LABELS](state, []);
    expect(state.records).toEqual([]);
  });
});
