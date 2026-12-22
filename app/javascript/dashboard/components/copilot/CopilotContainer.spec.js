import { nextTick } from 'vue';
import { flushPromises, shallowMount } from '@vue/test-utils';
import CopilotContainer from './CopilotContainer.vue';

const testState = vi.hoisted(() => ({
  dispatch: vi.fn(),
  refs: {},
  uiSettings: null,
  messageCounts: {},
  messageRecords: {},
}));

vi.mock('dashboard/composables', () => ({ useAlert: vi.fn() }));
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
          props: ['messages'],
          template: '<div />',
        },
      },
    },
  });

describe('CopilotContainer', () => {
  beforeEach(() => {
    testState.dispatch.mockReset();
    testState.dispatch.mockResolvedValue(undefined);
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

  it('stays closed when an older version left the Pergunte para IA open in it', () => {
    testState.uiSettings.value = {
      is_copilot_panel_open: true,
      is_conversation_ai_open: true,
    };
    const wrapper = mountComponent();
    expect(wrapper.findComponent({ name: 'Copilot' }).exists()).toBe(false);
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
});
