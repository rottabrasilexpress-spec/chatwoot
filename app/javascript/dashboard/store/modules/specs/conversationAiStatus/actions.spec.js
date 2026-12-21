import { createStore } from 'vuex';
import types from 'dashboard/store/mutation-types';
import conversationAiStatus, {
  conversationAiStatusPlugin,
} from 'dashboard/store/modules/conversationAiStatus';
import ConversationApi from 'dashboard/api/conversations';

vi.mock('dashboard/api/conversations', () => ({
  default: { getAiStatuses: vi.fn(), setAiPause: vi.fn() },
}));

describe('conversationAiStatus store module', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    vi.clearAllMocks();
  });

  afterEach(() => {
    vi.runOnlyPendingTimers();
    vi.clearAllTimers();
    vi.useRealTimers();
  });

  it('keeps reading after a message until the pause written by WhatsApp shows up', async () => {
    ConversationApi.getAiStatuses
      .mockResolvedValueOnce({
        data: { statuses: [{ conversation_id: '31', state: 'active' }] },
      })
      .mockResolvedValueOnce({
        data: { statuses: [{ conversation_id: '31', state: 'active' }] },
      })
      .mockResolvedValue({
        data: { statuses: [{ conversation_id: '31', state: 'blocked' }] },
      });
    const store = createStore({
      mutations: { [types.ADD_MESSAGE]: () => {} },
      modules: { conversationAiStatus },
      plugins: [conversationAiStatusPlugin],
    });
    const status = () =>
      store.getters['conversationAiStatus/getStatus'](31).state;
    store.dispatch('conversationAiStatus/subscribe', 31);
    store.dispatch('conversationAiStatus/ensure', 31);
    await vi.advanceTimersByTimeAsync(50);
    expect(status()).toBe('active');

    store.commit(types.ADD_MESSAGE, { conversation_id: 31, message_type: 1 });
    await vi.advanceTimersByTimeAsync(1550);
    // Still on while the automation has not paused it: no "?" in between.
    expect(status()).toBe('active');
    await vi.advanceTimersByTimeAsync(2550);
    expect(status()).toBe('blocked');
    store.dispatch('conversationAiStatus/unsubscribe', 31);
  });

  it('batches visible cards into one read and keeps failed status unknown', async () => {
    ConversationApi.getAiStatuses.mockResolvedValue({
      data: {
        statuses: [
          { conversation_id: '10', state: 'active' },
          { conversation_id: '11', state: 'blocked' },
        ],
      },
    });
    const store = createStore({ modules: { conversationAiStatus } });

    store.dispatch('conversationAiStatus/ensure', 10);
    store.dispatch('conversationAiStatus/ensure', 11);
    await vi.advanceTimersByTimeAsync(50);

    expect(ConversationApi.getAiStatuses).toHaveBeenCalledTimes(1);
    expect(ConversationApi.getAiStatuses).toHaveBeenCalledWith(['10', '11']);
    expect(store.getters['conversationAiStatus/getStatus'](10).state).toBe(
      'active'
    );
    expect(store.getters['conversationAiStatus/getStatus'](11).state).toBe(
      'blocked'
    );
  });

  it('refreshes a conversation after a message arrives', async () => {
    ConversationApi.getAiStatuses.mockResolvedValue({ data: { statuses: [] } });
    const store = createStore({
      mutations: { [types.ADD_MESSAGE]: () => {} },
      modules: { conversationAiStatus },
      plugins: [conversationAiStatusPlugin],
    });
    store.dispatch('conversationAiStatus/subscribe', 21);
    store.commit(types.ADD_MESSAGE, { conversation_id: 21 });
    await vi.advanceTimersByTimeAsync(1550);

    expect(ConversationApi.getAiStatuses).toHaveBeenCalledWith(['21']);
    expect(store.getters['conversationAiStatus/getStatus'](21).state).toBe(
      'unknown'
    );
    store.dispatch('conversationAiStatus/unsubscribe', 21);
  });

  it('fails closed when the status service rejects', async () => {
    ConversationApi.getAiStatuses.mockRejectedValue(new Error('offline'));
    const store = createStore({ modules: { conversationAiStatus } });

    store.dispatch('conversationAiStatus/ensure', 22);
    await vi.advanceTimersByTimeAsync(50);

    expect(store.getters['conversationAiStatus/getStatus'](22).state).toBe(
      'unknown'
    );
  });

  it('does not request AI status for a message outside the displayed cards', async () => {
    ConversationApi.getAiStatuses.mockResolvedValue({ data: { statuses: [] } });
    const store = createStore({
      mutations: { [types.ADD_MESSAGE]: () => {} },
      modules: { conversationAiStatus },
      plugins: [conversationAiStatusPlugin],
    });
    store.commit(types.ADD_MESSAGE, { conversation_id: 99 });
    await vi.advanceTimersByTimeAsync(1550);
    expect(ConversationApi.getAiStatuses).not.toHaveBeenCalled();
  });

  it('keeps a displayed header subscribed until the last badge unmounts', async () => {
    ConversationApi.getAiStatuses.mockResolvedValue({ data: { statuses: [] } });
    const store = createStore({
      mutations: { [types.ADD_MESSAGE]: () => {} },
      modules: { conversationAiStatus },
      plugins: [conversationAiStatusPlugin],
    });
    store.dispatch('conversationAiStatus/subscribe', 98);
    store.dispatch('conversationAiStatus/subscribe', 98);
    store.dispatch('conversationAiStatus/unsubscribe', 98);
    store.commit(types.ADD_MESSAGE, { conversation_id: 98 });
    await vi.advanceTimersByTimeAsync(1550);
    expect(ConversationApi.getAiStatuses).toHaveBeenCalledTimes(1);
    store.dispatch('conversationAiStatus/unsubscribe', 98);
    ConversationApi.getAiStatuses.mockClear();
    store.commit(types.ADD_MESSAGE, { conversation_id: 98 });
    await vi.advanceTimersByTimeAsync(1550);
    expect(ConversationApi.getAiStatuses).not.toHaveBeenCalled();
  });

  it('drops a pending visual refresh when the conversation leaves the screen', async () => {
    ConversationApi.getAiStatuses.mockResolvedValue({ data: { statuses: [] } });
    const store = createStore({
      mutations: { [types.ADD_MESSAGE]: () => {} },
      modules: { conversationAiStatus },
      plugins: [conversationAiStatusPlugin],
    });
    store.dispatch('conversationAiStatus/subscribe', 97);
    store.commit(types.ADD_MESSAGE, { conversation_id: 97 });
    store.dispatch('conversationAiStatus/unsubscribe', 97);
    await vi.advanceTimersByTimeAsync(1550);
    expect(ConversationApi.getAiStatuses).not.toHaveBeenCalled();
  });

  it('rechecks a hidden cached status when its conversation is opened again', async () => {
    ConversationApi.getAiStatuses.mockResolvedValue({
      data: { statuses: [{ conversation_id: '96', state: 'active' }] },
    });
    const store = createStore({
      mutations: { [types.ADD_MESSAGE]: () => {} },
      modules: { conversationAiStatus },
      plugins: [conversationAiStatusPlugin],
    });
    store.dispatch('conversationAiStatus/ensure', 96);
    await vi.advanceTimersByTimeAsync(50);
    ConversationApi.getAiStatuses.mockClear();
    store.commit(types.ADD_MESSAGE, { conversation_id: 96 });
    await vi.advanceTimersByTimeAsync(1550);
    expect(ConversationApi.getAiStatuses).not.toHaveBeenCalled();
    // Old but still shown: no "?" while it is read again.
    expect(store.getters['conversationAiStatus/getStatus'](96).state).toBe(
      'active'
    );
    expect(store.getters['conversationAiStatus/getStatus'](96).fetchedAt).toBe(
      0
    );
    ConversationApi.getAiStatuses.mockResolvedValue({
      data: { statuses: [{ conversation_id: '96', state: 'blocked' }] },
    });
    store.dispatch('conversationAiStatus/subscribe', 96);
    store.dispatch('conversationAiStatus/ensure', 96);
    await vi.advanceTimersByTimeAsync(50);
    expect(store.getters['conversationAiStatus/getStatus'](96).state).toBe(
      'blocked'
    );
    store.dispatch('conversationAiStatus/unsubscribe', 96);
  });

  it('cancels an unsent badge read on unmount and can reopen it normally', async () => {
    ConversationApi.getAiStatuses.mockResolvedValue({ data: { statuses: [] } });
    const store = createStore({ modules: { conversationAiStatus } });
    store.dispatch('conversationAiStatus/subscribe', 95);
    store.dispatch('conversationAiStatus/ensure', 95);
    store.dispatch('conversationAiStatus/unsubscribe', 95);
    await vi.advanceTimersByTimeAsync(50);
    expect(ConversationApi.getAiStatuses).not.toHaveBeenCalled();
    store.dispatch('conversationAiStatus/subscribe', 95);
    store.dispatch('conversationAiStatus/ensure', 95);
    await vi.advanceTimersByTimeAsync(50);
    expect(ConversationApi.getAiStatuses).toHaveBeenCalledTimes(1);
    store.dispatch('conversationAiStatus/unsubscribe', 95);
  });

  it('does not query n8n for messages received in a hidden tab', async () => {
    const hidden = vi.spyOn(document, 'hidden', 'get').mockReturnValue(true);
    ConversationApi.getAiStatuses.mockResolvedValue({ data: { statuses: [] } });
    const store = createStore({
      mutations: { [types.ADD_MESSAGE]: () => {} },
      modules: { conversationAiStatus },
      plugins: [conversationAiStatusPlugin],
    });
    store.dispatch('conversationAiStatus/subscribe', 94);
    store.commit(types.ADD_MESSAGE, { conversation_id: 94 });
    await vi.advanceTimersByTimeAsync(1550);
    const calls = ConversationApi.getAiStatuses.mock.calls.length;
    store.dispatch('conversationAiStatus/unsubscribe', 94);
    hidden.mockRestore();
    expect(calls).toBe(0);
  });

  it('invalidates a scheduled refresh if the agent hides the tab before it runs', async () => {
    const hidden = vi.spyOn(document, 'hidden', 'get').mockReturnValue(false);
    ConversationApi.getAiStatuses.mockResolvedValue({
      data: { statuses: [{ conversation_id: '93', state: 'active' }] },
    });
    const store = createStore({
      mutations: { [types.ADD_MESSAGE]: () => {} },
      modules: { conversationAiStatus },
      plugins: [conversationAiStatusPlugin],
    });
    store.dispatch('conversationAiStatus/subscribe', 93);
    store.dispatch('conversationAiStatus/ensure', 93);
    await vi.advanceTimersByTimeAsync(50);
    ConversationApi.getAiStatuses.mockClear();
    store.commit(types.ADD_MESSAGE, { conversation_id: 93 });
    hidden.mockReturnValue(true);
    await vi.advanceTimersByTimeAsync(1550);
    expect(ConversationApi.getAiStatuses).not.toHaveBeenCalled();
    expect(store.getters['conversationAiStatus/getStatus'](93).fetchedAt).toBe(
      0
    );
    store.dispatch('conversationAiStatus/unsubscribe', 93);
    hidden.mockRestore();
  });

  it('ignores an older in-flight response after a fresh refresh', async () => {
    let resolveFirst;
    let resolveSecond;
    const firstRequest = new Promise(resolve => {
      resolveFirst = resolve;
    });
    const secondRequest = new Promise(resolve => {
      resolveSecond = resolve;
    });
    ConversationApi.getAiStatuses
      .mockReturnValueOnce(firstRequest)
      .mockReturnValueOnce(secondRequest);
    const store = createStore({ modules: { conversationAiStatus } });

    store.dispatch('conversationAiStatus/ensure', 23);
    await vi.advanceTimersByTimeAsync(50);
    store.dispatch('conversationAiStatus/refresh', 23);
    await vi.advanceTimersByTimeAsync(50);

    resolveSecond({
      data: { statuses: [{ conversation_id: '23', state: 'blocked' }] },
    });
    await Promise.resolve();
    await Promise.resolve();
    expect(store.getters['conversationAiStatus/getStatus'](23).state).toBe(
      'blocked'
    );

    resolveFirst({
      data: { statuses: [{ conversation_id: '23', state: 'active' }] },
    });
    await Promise.resolve();
    await Promise.resolve();

    expect(store.getters['conversationAiStatus/getStatus'](23).state).toBe(
      'blocked'
    );
  });

  describe('setState (the AI switch)', () => {
    it('sends one change for a burst of clicks and locks every copy until the cooldown ends', async () => {
      let answer;
      ConversationApi.setAiPause.mockImplementation(
        () =>
          new Promise(resolve => {
            answer = resolve;
          })
      );
      const store = createStore({ modules: { conversationAiStatus } });
      const first = store.dispatch('conversationAiStatus/setState', {
        conversationId: 31,
        desired: 'blocked',
      });
      const clicks = await Promise.all(
        Array.from({ length: 20 }, () =>
          store.dispatch('conversationAiStatus/setState', {
            conversationId: 31,
            desired: 'active',
          })
        )
      );
      expect(clicks.every(result => result.ignored)).toBe(true);
      expect(store.getters['conversationAiStatus/isBusy'](31)).toBe(true);
      answer({ data: { state: 'blocked' } });
      await expect(first).resolves.toEqual({ state: 'blocked' });
      expect(ConversationApi.setAiPause).toHaveBeenCalledTimes(1);
      expect(ConversationApi.setAiPause.mock.calls[0][1].state).toBe('blocked');
      expect(ConversationApi.setAiPause.mock.calls[0][1].requestId).toMatch(
        /^[a-f0-9-]{16,64}$/
      );
      expect(store.getters['conversationAiStatus/getStatus'](31).state).toBe(
        'blocked'
      );
      expect(store.getters['conversationAiStatus/isBusy'](31)).toBe(true);
      await vi.advanceTimersByTimeAsync(1500);
      expect(store.getters['conversationAiStatus/isBusy'](31)).toBe(false);
    });

    it('keeps the confirmed state over a read that was already in flight', async () => {
      let readAnswer;
      ConversationApi.getAiStatuses.mockImplementation(
        () =>
          new Promise(resolve => {
            readAnswer = resolve;
          })
      );
      ConversationApi.setAiPause.mockResolvedValue({
        data: { state: 'active' },
      });
      const store = createStore({ modules: { conversationAiStatus } });
      store.dispatch('conversationAiStatus/ensure', 32);
      await vi.advanceTimersByTimeAsync(50);
      await store.dispatch('conversationAiStatus/setState', {
        conversationId: 32,
        desired: 'active',
      });
      readAnswer({
        data: { statuses: [{ conversation_id: '32', state: 'blocked' }] },
      });
      await vi.advanceTimersByTimeAsync(0);
      expect(store.getters['conversationAiStatus/getStatus'](32).state).toBe(
        'active'
      );
    });

    it('releases the switch at once and keeps the old state when the change fails', async () => {
      ConversationApi.setAiPause.mockRejectedValue(new Error('offline'));
      const store = createStore({ modules: { conversationAiStatus } });
      await expect(
        store.dispatch('conversationAiStatus/setState', {
          conversationId: 33,
          desired: 'blocked',
        })
      ).rejects.toThrow('offline');
      expect(store.getters['conversationAiStatus/isBusy'](33)).toBe(false);
      expect(store.getters['conversationAiStatus/getStatus'](33).state).toBe(
        'unknown'
      );
    });

    it('refuses an answer without a confirmed state', async () => {
      ConversationApi.setAiPause.mockResolvedValue({ data: { ok: true } });
      const store = createStore({ modules: { conversationAiStatus } });
      await expect(
        store.dispatch('conversationAiStatus/setState', {
          conversationId: 34,
          desired: 'blocked',
        })
      ).rejects.toThrow('unconfirmed');
      expect(store.getters['conversationAiStatus/isBusy'](34)).toBe(false);
    });

    it('keeps two conversations independent', async () => {
      ConversationApi.setAiPause.mockResolvedValue({
        data: { state: 'blocked' },
      });
      const store = createStore({ modules: { conversationAiStatus } });
      await store.dispatch('conversationAiStatus/setState', {
        conversationId: 35,
        desired: 'blocked',
      });
      const other = await store.dispatch('conversationAiStatus/setState', {
        conversationId: 36,
        desired: 'blocked',
      });
      expect(other).toEqual({ state: 'blocked' });
      expect(ConversationApi.setAiPause).toHaveBeenCalledTimes(2);
    });
  });
  it('does not refresh the switch for an activity note', async () => {
    ConversationApi.getAiStatuses.mockResolvedValue({ data: { statuses: [] } });
    const store = createStore({
      mutations: { [types.ADD_MESSAGE]: () => {} },
      modules: { conversationAiStatus },
      plugins: [conversationAiStatusPlugin],
    });
    store.dispatch('conversationAiStatus/subscribe', 40);
    store.commit(types.ADD_MESSAGE, { conversation_id: 40, message_type: 2 });
    await vi.advanceTimersByTimeAsync(1550);
    expect(ConversationApi.getAiStatuses).not.toHaveBeenCalled();
    store.dispatch('conversationAiStatus/unsubscribe', 40);
  });

  it('keeps whether the chat can be paused', async () => {
    ConversationApi.getAiStatuses.mockResolvedValue({
      data: {
        statuses: [
          { conversation_id: '41', state: 'active', toggleable: true },
          { conversation_id: '42', state: 'active', toggleable: false },
        ],
      },
    });
    const store = createStore({ modules: { conversationAiStatus } });
    store.dispatch('conversationAiStatus/ensure', 41);
    store.dispatch('conversationAiStatus/ensure', 42);
    await vi.advanceTimersByTimeAsync(50);
    expect(store.getters['conversationAiStatus/getStatus'](41).toggleable).toBe(
      true
    );
    expect(store.getters['conversationAiStatus/getStatus'](42).toggleable).toBe(
      false
    );
  });
  it('re-reads the other conversations on screen after a change (same client, other chat)', async () => {
    ConversationApi.getAiStatuses.mockResolvedValue({
      data: {
        statuses: [
          { conversation_id: '51', state: 'active', toggleable: true },
        ],
      },
    });
    ConversationApi.setAiPause.mockResolvedValue({ data: { state: 'active' } });
    const store = createStore({ modules: { conversationAiStatus } });
    store.dispatch('conversationAiStatus/subscribe', 50);
    store.dispatch('conversationAiStatus/subscribe', 51);
    await store.dispatch('conversationAiStatus/setState', {
      conversationId: 50,
      desired: 'active',
    });
    await vi.advanceTimersByTimeAsync(50);
    expect(ConversationApi.getAiStatuses).toHaveBeenCalledWith(['51']);
    expect(store.getters['conversationAiStatus/getStatus'](51).state).toBe(
      'active'
    );
    store.dispatch('conversationAiStatus/unsubscribe', 50);
    store.dispatch('conversationAiStatus/unsubscribe', 51);
  });
});

describe('conversationAiStatus instant switch', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    vi.resetAllMocks();
  });
  afterEach(() => {
    vi.runOnlyPendingTimers();
    vi.clearAllTimers();
    vi.useRealTimers();
  });

  const build = () =>
    createStore({
      mutations: { [types.ADD_MESSAGE]: () => {} },
      modules: { conversationAiStatus },
      plugins: [conversationAiStatusPlugin],
    });
  // Starts from a status already read (the batch read itself is covered above).
  const loaded = async (store, id, state) => {
    store.dispatch('conversationAiStatus/subscribe', id);
    store.commit('conversationAiStatus/SET_EXPECTED', {
      conversationId: String(id),
      status: state,
    });
  };
  const status = (store, id) =>
    store.getters['conversationAiStatus/getStatus'](id).state;

  it('moves the switch on click before the server answers', async () => {
    const store = build();
    await loaded(store, 50, 'blocked');
    let answer;
    ConversationApi.setAiPause.mockReturnValue(
      new Promise(resolve => {
        answer = resolve;
      })
    );
    const change = store.dispatch('conversationAiStatus/setState', {
      conversationId: 50,
      desired: 'active',
    });
    expect(status(store, 50)).toBe('active');
    answer({ data: { state: 'active' } });
    await change;
    expect(status(store, 50)).toBe('active');
    store.dispatch('conversationAiStatus/unsubscribe', 50);
  });

  it('puts the switch back when the change fails', async () => {
    const store = build();
    await loaded(store, 51, 'blocked');
    ConversationApi.setAiPause.mockRejectedValue(new Error('down'));
    await expect(
      store.dispatch('conversationAiStatus/setState', {
        conversationId: 51,
        desired: 'active',
      })
    ).rejects.toThrow('down');
    expect(status(store, 51)).toBe('blocked');
    store.dispatch('conversationAiStatus/unsubscribe', 51);
  });

  it('keeps the known state when a read fails, then reads again', async () => {
    const store = build();
    await loaded(store, 52, 'active');
    ConversationApi.getAiStatuses.mockRejectedValueOnce(new Error('slow'));
    store.dispatch('conversationAiStatus/refresh', 52);
    await vi.advanceTimersByTimeAsync(50);
    expect(status(store, 52)).toBe('active');
    ConversationApi.getAiStatuses.mockResolvedValueOnce({
      data: {
        statuses: [
          { conversation_id: '52', state: 'blocked', toggleable: true },
        ],
      },
    });
    await vi.advanceTimersByTimeAsync(4100);
    expect(status(store, 52)).toBe('blocked');
    store.dispatch('conversationAiStatus/unsubscribe', 52);
  });

  it('turns off at once when the agent sends a message, and on with "att, Rotta"', async () => {
    const store = build();
    await loaded(store, 53, 'active');
    // The automation is still behind: the old state comes back first.
    ConversationApi.getAiStatuses.mockResolvedValue({
      data: {
        statuses: [
          { conversation_id: '53', state: 'active', toggleable: true },
        ],
      },
    });
    store.commit(types.ADD_MESSAGE, {
      conversation_id: 53,
      message_type: 1,
      status: 'progress',
      content: 'Oi, tudo bem?',
    });
    expect(status(store, 53)).toBe('blocked');
    await vi.advanceTimersByTimeAsync(4100);
    expect(status(store, 53)).toBe('blocked');

    ConversationApi.getAiStatuses.mockResolvedValue({
      data: {
        statuses: [
          { conversation_id: '53', state: 'blocked', toggleable: true },
        ],
      },
    });
    store.commit(types.ADD_MESSAGE, {
      conversation_id: 53,
      message_type: 1,
      status: 'progress',
      content: 'Att, Rotta',
    });
    expect(status(store, 53)).toBe('active');
    store.dispatch('conversationAiStatus/unsubscribe', 53);
  });

  it('ignores private notes', async () => {
    const store = build();
    await loaded(store, 54, 'active');
    store.commit(types.ADD_MESSAGE, {
      conversation_id: 54,
      message_type: 1,
      status: 'progress',
      private: true,
      content: 'nota',
    });
    expect(status(store, 54)).toBe('active');
    store.dispatch('conversationAiStatus/unsubscribe', 54);
  });
});
