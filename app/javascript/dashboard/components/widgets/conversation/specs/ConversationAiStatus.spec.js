import { flushPromises, mount } from '@vue/test-utils';
import { createStore } from 'vuex';
import ConversationAiStatus from '../ConversationAiStatus.vue';

vi.mock('vue-i18n', () => ({
  useI18n: () => ({
    t: key => (key.endsWith('UNKNOWN_SHORT') ? '?' : key.split('.').at(-1)),
  }),
}));

const alert = vi.hoisted(() => vi.fn());
vi.mock('dashboard/composables', () => ({ useAlert: alert }));

const mountStatus = (status, { busy = false, setState, row } = {}) => {
  const store = createStore({
    getters: {
      getConversationById: () => () => ({ meta: { sender: { name: 'Ana' } } }),
    },
    modules: {
      conversationAiStatus: {
        namespaced: true,
        getters: {
          getStatus: () => () => status,
          isBusy: () => () => busy,
        },
        actions: {
          ensure: vi.fn(),
          subscribe: vi.fn(),
          unsubscribe: vi.fn(),
          refresh: vi.fn(),
          setState: setState || vi.fn(),
        },
      },
    },
  });

  if (row) {
    return mount(
      {
        components: { ConversationAiStatus },
        template:
          '<div @click="row"><ConversationAiStatus :conversation-id="42" density="card" /></div>',
        methods: { row },
      },
      { global: { plugins: [store] } }
    );
  }

  return mount(ConversationAiStatus, {
    props: { conversationId: 42 },
    global: { plugins: [store] },
  });
};

describe('ConversationAiStatus', () => {
  it('refreshes on return to the tab and removes the visibility listener on unmount', async () => {
    const hidden = vi.spyOn(document, 'hidden', 'get').mockReturnValue(true);
    const wrapper = mountStatus({ state: 'unknown' });
    const dispatch = vi.spyOn(wrapper.vm.$store, 'dispatch');
    hidden.mockReturnValue(false);
    document.dispatchEvent(new Event('visibilitychange'));
    expect(dispatch).toHaveBeenCalledWith('conversationAiStatus/ensure', 42);
    await wrapper.setProps({ conversationId: 43 });
    expect(dispatch).toHaveBeenCalledWith(
      'conversationAiStatus/unsubscribe',
      42
    );
    expect(dispatch).toHaveBeenCalledWith('conversationAiStatus/subscribe', 43);
    wrapper.unmount();
    expect(dispatch).toHaveBeenCalledWith(
      'conversationAiStatus/unsubscribe',
      43
    );
    dispatch.mockClear();
    document.dispatchEvent(new Event('visibilitychange'));
    expect(dispatch).not.toHaveBeenCalled();
    hidden.mockRestore();
    dispatch.mockRestore();
  });
  it('shows a red OFF badge when the AI is blocked', () => {
    const wrapper = mountStatus({ state: 'blocked' });

    expect(wrapper.get('[data-ai-status="blocked"]').text()).toContain('OFF');
    expect(wrapper.get('[data-ai-status="blocked"]').classes()).toContain(
      'text-n-ruby-11'
    );
    wrapper.unmount();
  });

  it('shows a green ON badge when the AI is active', () => {
    const wrapper = mountStatus({ state: 'active' });

    expect(wrapper.get('[data-ai-status="active"]').text()).toContain('ON');
    expect(wrapper.get('[data-ai-status="active"]').classes()).toContain(
      'text-n-teal-11'
    );
    wrapper.unmount();
  });

  it('never presents an unavailable status as active', () => {
    const wrapper = mountStatus({ state: 'unknown' });

    expect(wrapper.find('[data-ai-status="active"]').exists()).toBe(false);
    expect(wrapper.find('[data-ai-status="blocked"]').exists()).toBe(false);
    expect(wrapper.get('[data-ai-status="unknown"]').text()).toContain('?');
    wrapper.unmount();
  });

  describe('click to turn the AI on and off', () => {
    beforeEach(() => alert.mockClear());

    it('turns an active AI off, names the client and never opens the row', async () => {
      const setState = vi.fn(() => ({ state: 'blocked' }));
      const row = vi.fn();
      const wrapper = mountStatus(
        { state: 'active', toggleable: true },
        { setState, row }
      );
      await wrapper.find('button[role="switch"]').trigger('click');
      await flushPromises();
      expect(setState).toHaveBeenCalledWith(expect.anything(), {
        conversationId: 42,
        desired: 'blocked',
      });
      expect(alert).toHaveBeenCalledWith('TURNED_OFF');
      expect(row).not.toHaveBeenCalled();
    });

    it('turns a paused AI on', async () => {
      const setState = vi.fn(() => ({ state: 'active' }));
      const wrapper = mountStatus(
        { state: 'blocked', toggleable: true },
        { setState }
      );
      await wrapper.find('button').trigger('click');
      await flushPromises();
      expect(setState.mock.calls[0][1].desired).toBe('active');
      expect(alert).toHaveBeenCalledWith('TURNED_ON');
    });

    it('does nothing while the state is unknown or a change is running', async () => {
      const setState = vi.fn();
      const unknown = mountStatus({ state: 'unknown' }, { setState });
      await unknown.find('button').trigger('click');
      expect(unknown.find('button').attributes('aria-disabled')).toBe('true');
      const busy = mountStatus(
        { state: 'active', toggleable: true },
        { setState, busy: true }
      );
      await busy.find('button').trigger('click');
      expect(busy.find('button').attributes('aria-busy')).toBe('true');
      expect(setState).not.toHaveBeenCalled();
    });

    it('says nothing changed and re-reads the real state when the change fails', async () => {
      const setState = vi.fn(() => Promise.reject(new Error('offline')));
      const wrapper = mountStatus(
        { state: 'active', toggleable: true },
        { setState }
      );
      const dispatch = vi.spyOn(wrapper.vm.$store, 'dispatch');
      await wrapper.find('button').trigger('click');
      await flushPromises();
      expect(alert).toHaveBeenCalledWith('FAILED OFFLINE');
      expect(dispatch).toHaveBeenCalledWith('conversationAiStatus/refresh', 42);
    });

    it('stays silent when another copy of the switch already started the change', async () => {
      const setState = vi.fn(() => ({ ignored: true }));
      const wrapper = mountStatus(
        { state: 'active', toggleable: true },
        { setState }
      );
      await wrapper.find('button').trigger('click');
      await flushPromises();
      expect(alert).not.toHaveBeenCalled();
    });
  });
  it('is not clickable for a chat that cannot be paused (group or @lid)', async () => {
    const setState = vi.fn();
    const wrapper = mountStatus(
      { state: 'active', toggleable: false },
      { setState }
    );
    await wrapper.find('button').trigger('click');
    expect(wrapper.find('button').attributes('aria-disabled')).toBe('true');
    expect(setState).not.toHaveBeenCalled();
  });
});
