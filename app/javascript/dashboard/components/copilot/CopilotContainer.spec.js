import { nextTick, ref } from 'vue';
import { flushPromises, shallowMount } from '@vue/test-utils';
import CopilotContainer from './CopilotContainer.vue';

const testState = vi.hoisted(() => ({
  dispatch: vi.fn(),
  refs: {},
  uiSettings: null,
  messageCounts: {},
  messageRecords: {},
  loadThreads: vi.fn(),
}));

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
vi.mock('dashboard/api/captain/copilotThreads', () => ({
  default: { get: testState.loadThreads },
}));
vi.mock('dashboard/composables/useConfig', () => ({
  useConfig: () => ({ isEnterprise: true }),
}));
vi.mock('dashboard/composables/useUISettings', async () => {
  const { ref: createRef } = await import('vue');
  const uiSettings = createRef({ is_copilot_panel_open: true });
  testState.uiSettings = uiSettings;
  return {
    useUISettings: () => ({
      uiSettings,
      updateUISettings: vi.fn(),
    }),
  };
});
vi.mock('@vueuse/core', async () => {
  const { ref: createRef } = await import('vue');
  testState.windowWidth = createRef(1024);
  return { useWindowSize: () => ({ width: testState.windowWidth }) };
});
vi.mock('dashboard/composables/store', async () => {
  const { ref: createRef } = await import('vue');
  const refs = {
    getCurrentUser: createRef({ id: 1 }),
    'captainAssistants/getRecords': createRef([{ id: 7 }]),
    'captainAssistants/getUIFlags': createRef({ fetchingList: false }),
    getCopilotAssistant: createRef(null),
    getSelectedChat: createRef({ id: 1 }),
    getLastEmailInSelectedChat: createRef({ message_type: 0 }),
    getCurrentAccountId: createRef(1),
    'accounts/isFeatureEnabledonAccount': createRef(() => true),
    messageRevision: createRef(0),
  };
  testState.refs = refs;

  const getMessagesForThreadId = threadId => {
    Reflect.get(refs.messageRevision, 'value');
    if (!threadId) return [];
    if (
      Object.prototype.hasOwnProperty.call(testState.messageRecords, threadId)
    ) {
      return testState.messageRecords[threadId];
    }
    if (
      !Object.prototype.hasOwnProperty.call(testState.messageCounts, threadId)
    ) {
      return [{ id: threadId }];
    }
    return Array.from(
      { length: testState.messageCounts[threadId] || 0 },
      (_, index) => ({
        id: index + 1,
        message_type: 'assistant',
      })
    );
  };

  return {
    useMapGetter: key => refs[key],
    useStore: () => ({
      dispatch: testState.dispatch,
      getters: {
        'copilotMessages/getMessagesByThreadId': getMessagesForThreadId,
      },
    }),
  };
});

const mountComponent = () =>
  shallowMount(CopilotContainer, {
    global: {
      directives: { onClickOutside: {} },
      stubs: {
        Copilot: {
          name: 'Copilot',
          props: ['messages', 'responsePending', 'responseError'],
          template: '<div />',
        },
      },
    },
  });

describe('CopilotContainer', () => {
  beforeEach(() => {
    testState.dispatch.mockReset();
    testState.dispatch.mockResolvedValue(undefined);
    testState.loadThreads.mockResolvedValue({ data: { payload: [] } });
    testState.messageCounts = {};
    testState.messageRecords = {};
    testState.uiSettings.value = { is_copilot_panel_open: true };
    testState.refs.getSelectedChat.value = { id: 1 };
    testState.windowWidth.value = 1024;
  });

  it('does not cover a phone screen with a panel another device left open', async () => {
    testState.windowWidth.value = 390;
    const wrapper = mountComponent();
    expect(wrapper.findComponent({ name: 'Copilot' }).exists()).toBe(false);

    testState.uiSettings.value = { is_copilot_panel_open: false };
    await nextTick();
    testState.uiSettings.value = { is_copilot_panel_open: true };
    await nextTick();
    expect(wrapper.findComponent({ name: 'Copilot' }).exists()).toBe(true);
  });

  it('clears the selected thread when the conversation changes', async () => {
    testState.dispatch.mockImplementation(action =>
      action === 'copilotThreads/create'
        ? Promise.resolve({ id: 99 })
        : Promise.resolve()
    );
    const wrapper = mountComponent();
    const copilot = wrapper.findComponent({ name: 'Copilot' });

    copilot.vm.$emit('sendMessage', 'Draft a reply');
    await flushPromises();
    expect(copilot.props('messages')).toEqual([{ id: 99 }]);

    testState.refs.getSelectedChat.value = { id: 2 };
    await nextTick();

    expect(copilot.props('messages')).toEqual([]);
  });

  it('restores the private conversation AI history when the panel opens', async () => {
    testState.uiSettings.value = {
      is_copilot_panel_open: true,
      is_conversation_ai_open: true,
    };
    testState.refs.getSelectedChat.value = { display_id: 2294 };
    testState.loadThreads.mockResolvedValue({
      data: { payload: [{ id: 55 }] },
    });
    testState.dispatch.mockImplementation((action, payload) => {
      if (action === 'copilotMessages/get') {
        testState.messageCounts[Number(payload?.threadId ?? payload)] = 1;
        return Promise.resolve([{ id: 1, message_type: 'assistant' }]);
      }
      return Promise.resolve();
    });

    const wrapper = mountComponent();
    await flushPromises();

    expect(testState.loadThreads).toHaveBeenCalledWith({
      conversation_id: 2294,
      request_type: 'conversation_ai',
    });
    expect(testState.dispatch).toHaveBeenCalledWith('copilotMessages/get', 55);
    expect(
      wrapper.findComponent({ name: 'Copilot' }).props('messages')
    ).toEqual([{ id: 1, message_type: 'assistant' }]);

    wrapper.unmount();
  });

  it('retains old messages when a conversation AI thread receives a new request', async () => {
    testState.uiSettings.value = {
      is_copilot_panel_open: true,
      is_conversation_ai_open: true,
    };
    testState.refs.getSelectedChat.value = { display_id: 2304 };
    testState.dispatch.mockImplementation((action, payload) => {
      if (action === 'copilotThreads/create') {
        return Promise.resolve({ id: 55, copilot_message_id: 90 });
      }
      if (action === 'copilotMessages/get') {
        testState.messageCounts[Number(payload?.threadId ?? payload)] = 1;
        testState.messageRecords = {
          ...testState.messageRecords,
          [Number(payload?.threadId ?? payload)]: [
            { id: 12, message_type: 'assistant' },
            { id: 90, message_type: 'user' },
            { id: 91, message_type: 'assistant' },
          ],
        };
      }
      return Promise.resolve();
    });

    const wrapper = mountComponent();
    const copilot = wrapper.findComponent({ name: 'Copilot' });
    await flushPromises();
    copilot.vm.$emit('sendMessage', 'Pergunta nova');
    await flushPromises();

    expect(copilot.props('messages')).toEqual([
      { id: 12, message_type: 'assistant' },
      { id: 90, message_type: 'user' },
      { id: 91, message_type: 'assistant' },
    ]);
    expect(testState.dispatch).toHaveBeenCalledWith('getConversation', 2304);

    wrapper.unmount();
  });

  it('retains the history when the thread response omits the message marker', async () => {
    testState.uiSettings.value = {
      is_copilot_panel_open: true,
      is_conversation_ai_open: true,
    };
    testState.refs.getSelectedChat.value = { display_id: 2304 };
    testState.dispatch.mockImplementation((action, payload) => {
      if (action === 'copilotThreads/create') {
        return Promise.resolve({ id: 56 });
      }
      if (action === 'copilotMessages/get') {
        testState.messageCounts[Number(payload?.threadId ?? payload)] = 1;
        testState.messageRecords = {
          [Number(payload?.threadId ?? payload)]: [
            { id: 12, message_type: 'assistant' },
            {
              id: 90,
              message_type: 'user',
              message: { content: 'Pergunta nova' },
            },
            { id: 91, message_type: 'assistant' },
          ],
        };
      }
      return Promise.resolve();
    });

    const wrapper = mountComponent();
    const copilot = wrapper.findComponent({ name: 'Copilot' });
    await flushPromises();
    copilot.vm.$emit('sendMessage', 'Pergunta nova');
    await flushPromises();

    expect(copilot.props('messages')).toEqual([
      { id: 12, message_type: 'assistant' },
      {
        id: 90,
        message_type: 'user',
        message: { content: 'Pergunta nova' },
      },
      { id: 91, message_type: 'assistant' },
    ]);

    wrapper.unmount();
  });

  it('normalizes known assistant typos without changing user messages', async () => {
    testState.uiSettings.value = {
      is_copilot_panel_open: true,
      is_conversation_ai_open: true,
    };
    testState.refs.getSelectedChat.value = { display_id: 2304 };
    testState.dispatch.mockImplementation((action, payload) => {
      if (action === 'copilotThreads/create') {
        return Promise.resolve({ id: 57 });
      }
      if (action === 'copilotMessages/get') {
        testState.messageRecords = {
          [Number(payload?.threadId ?? payload)]: [
            { id: 90, message_type: 'user', message: 'Pergunta' },
            {
              id: 91,
              message_type: 'assistant',
              message: { content: 'Nenhuma etiqueta foi encontrada; cree-a.' },
            },
            {
              id: 92,
              message_type: 'assistant',
              message: { content: 'nenhuna etiqueta foi afetada.' },
            },
          ],
        };
      }
      return Promise.resolve();
    });

    const wrapper = mountComponent();
    const copilot = wrapper.findComponent({ name: 'Copilot' });
    await flushPromises();
    copilot.vm.$emit('sendMessage', 'Pergunta');
    await flushPromises();

    expect(copilot.props('messages')).toEqual([
      { id: 90, message_type: 'user', message: 'Pergunta' },
      {
        id: 91,
        message_type: 'assistant',
        message: { content: 'Nenhuma etiqueta foi encontrada; crie-a.' },
      },
      {
        id: 92,
        message_type: 'assistant',
        message: { content: 'nenhuma etiqueta foi afetada.' },
      },
    ]);

    wrapper.unmount();
  });

  it('ignores a thread created for a conversation that is no longer selected', async () => {
    let resolveRequest;
    testState.dispatch.mockImplementation(action => {
      if (action !== 'copilotThreads/create') return Promise.resolve();
      return new Promise(resolve => {
        resolveRequest = resolve;
      });
    });
    const wrapper = mountComponent();
    const copilot = wrapper.findComponent({ name: 'Copilot' });

    copilot.vm.$emit('sendMessage', 'Draft a reply');
    await nextTick();
    testState.refs.getSelectedChat.value = { id: 2 };
    await nextTick();
    resolveRequest({ id: 99 });
    await flushPromises();

    expect(copilot.props('messages')).toEqual([]);
  });

  it('polls responses independently when two conversations are active', async () => {
    vi.useFakeTimers();
    testState.uiSettings.value = {
      is_copilot_panel_open: true,
      is_conversation_ai_open: true,
    };

    const messageGetCalls = new Map();
    let nextThreadId = 99;
    testState.dispatch.mockImplementation((action, payload) => {
      if (action === 'copilotThreads/get') return Promise.resolve([]);
      if (action === 'copilotThreads/create') {
        nextThreadId += 1;
        return Promise.resolve({ id: nextThreadId });
      }
      if (action === 'copilotMessages/get') {
        const threadId = Number(payload);
        const calls = (messageGetCalls.get(threadId) || 0) + 1;
        messageGetCalls.set(threadId, calls);
        // The second conversation already has an answer when the first poll
        // continues. The first thread must still be polled independently.
        if (threadId === 101 && calls === 1) {
          testState.messageCounts[threadId] = 1;
        }
        // The first conversation receives its answer on its second fetch.
        if (threadId === 100 && calls >= 2) {
          testState.messageCounts[threadId] = 1;
        }
      }
      return Promise.resolve();
    });

    const wrapper = mountComponent();
    const copilot = wrapper.findComponent({ name: 'Copilot' });

    await flushPromises();
    copilot.vm.$emit('sendMessage', 'Pergunta do chat 1');
    await flushPromises();

    testState.refs.getSelectedChat.value = { id: 2 };
    await nextTick();
    await flushPromises();

    copilot.vm.$emit('sendMessage', 'Pergunta do chat 2');
    await flushPromises();
    await vi.advanceTimersByTimeAsync(4200);
    await flushPromises();

    expect(messageGetCalls.get(100)).toBeGreaterThanOrEqual(2);
    expect(messageGetCalls.get(101)).toBeGreaterThanOrEqual(1);

    wrapper.unmount();
    vi.useRealTimers();
  });

  it('recovers from a transient response fetch failure without resending the question', async () => {
    vi.useFakeTimers();
    testState.uiSettings.value = {
      is_copilot_panel_open: true,
      is_conversation_ai_open: true,
    };
    let fetches = 0;
    testState.dispatch.mockImplementation(action => {
      if (action === 'copilotThreads/create') {
        return Promise.resolve({ id: 60, copilot_message_id: 90 });
      }
      if (action === 'copilotMessages/get') {
        fetches += 1;
        if (fetches === 1) return Promise.reject(new Error('Network error'));
        testState.messageRecords[60] = [
          { id: 90, message_type: 'user' },
          { id: 91, message_type: 'assistant', message: { in_reply_to: 90 } },
        ];
        testState.refs.messageRevision.value += 1;
      }
      return Promise.resolve();
    });
    const wrapper = mountComponent();
    const copilot = wrapper.findComponent({ name: 'Copilot' });
    await flushPromises();
    copilot.vm.$emit('sendMessage', 'Resumo interno');
    await flushPromises();
    await vi.advanceTimersByTimeAsync(4200);
    await flushPromises();

    expect(fetches).toBe(2);
    expect(copilot.props('responsePending')).toBe(false);
    expect(copilot.props('responseError')).toBe('');
    expect(
      testState.dispatch.mock.calls.filter(
        ([action]) => action === 'copilotThreads/create'
      )
    ).toHaveLength(1);
    wrapper.unmount();
    vi.useRealTimers();
  });

  it('ends the waiting state when no answer arrives within the response deadline', async () => {
    vi.useFakeTimers();
    testState.uiSettings.value = {
      is_copilot_panel_open: true,
      is_conversation_ai_open: true,
    };
    testState.dispatch.mockImplementation(action =>
      Promise.resolve(
        action === 'copilotThreads/create'
          ? { id: 61, copilot_message_id: 90 }
          : undefined
      )
    );
    const wrapper = mountComponent();
    const copilot = wrapper.findComponent({ name: 'Copilot' });
    await flushPromises();
    copilot.vm.$emit('sendMessage', 'Resumo interno');
    await flushPromises();
    await vi.advanceTimersByTimeAsync(182000);
    await flushPromises();

    expect(copilot.props('responsePending')).toBe(false);
    expect(copilot.props('responseError')).toBeTruthy();
    wrapper.unmount();
    vi.useRealTimers();
  });

  it('ignores private history returned after switching customers', async () => {
    testState.uiSettings.value = {
      is_copilot_panel_open: true,
      is_conversation_ai_open: true,
    };
    let finishFirst;
    testState.loadThreads.mockImplementation(
      ({ conversation_id: conversationId }) =>
        conversationId === 1
          ? new Promise(resolve => {
              finishFirst = resolve;
            })
          : Promise.resolve({ data: { payload: [] } })
    );
    const wrapper = mountComponent();
    await flushPromises();
    testState.refs.getSelectedChat.value = { id: 2 };
    await flushPromises();
    finishFirst({ data: { payload: [{ id: 99 }] } });
    await flushPromises();
    expect(testState.dispatch).not.toHaveBeenCalledWith(
      'copilotMessages/get',
      99
    );
    expect(
      wrapper.findComponent({ name: 'Copilot' }).props('messages')
    ).toEqual([]);
    wrapper.unmount();
  });
});
