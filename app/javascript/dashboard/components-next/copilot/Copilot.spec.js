import { shallowMount } from '@vue/test-utils';
import Copilot from './Copilot.vue';

vi.mock('dashboard/composables', () => ({ useTrack: vi.fn() }));
vi.mock('dashboard/composables/useUISettings', () => ({
  useUISettings: () => ({ updateUISettings: vi.fn() }),
}));

describe('conversation AI response state', () => {
  it('keeps the automatic review outside the scrolling conversation history', () => {
    const wrapper = shallowMount(Copilot, {
      props: {
        conversationInboxType: 'Channel::Api',
        conversationAiMode: true,
        messages: [
          { id: 90, message_type: 'user', message: { content: 'Resumo' } },
        ],
      },
      slots: { 'automatic-brief': '<div data-test-brief>Reajuste</div>' },
    });

    expect(
      wrapper.vm.$refs.chatContainer.contains(
        wrapper.get('[data-test-brief]').element
      )
    ).toBe(false);
  });

  it('folds the automatic review away once the agent asks, and reopens it on demand', async () => {
    const wrapper = shallowMount(Copilot, {
      props: {
        conversationInboxType: 'Channel::Api',
        conversationAiMode: true,
        conversationId: 7,
      },
      slots: { 'automatic-brief': '<div data-test-brief>Reajuste</div>' },
    });
    const toggle = wrapper.get('[aria-controls="rotta-ai-brief-body"]');
    const body = () => wrapper.get('#rotta-ai-brief-body').element;

    expect(toggle.attributes('aria-expanded')).toBe('true');
    wrapper
      .findComponent({ name: 'CopilotInput' })
      .vm.$emit('send', 'Pendências?');
    await wrapper.vm.$nextTick();
    expect(body().style.display).toBe('none');
    expect(wrapper.emitted('sendMessage')).toHaveLength(1);

    await toggle.trigger('click');
    expect(body().style.display).toBe('');
  });

  it('shows a recoverable error instead of thinking forever after a response timeout', () => {
    const wrapper = shallowMount(Copilot, {
      props: {
        conversationInboxType: 'Channel::Api',
        conversationAiMode: true,
        messages: [
          { id: 90, message_type: 'user', message: { content: 'Resumo' } },
        ],
        responsePending: false,
        responseError: 'A resposta demorou mais que o esperado.',
      },
    });

    expect(wrapper.findComponent({ name: 'CopilotLoader' }).exists()).toBe(
      false
    );
    expect(wrapper.text()).toContain('A resposta demorou mais que o esperado.');
    const retry = wrapper.find('[data-conversation-ai-refresh]');
    expect(retry.exists()).toBe(true);
    retry.trigger('click');
    expect(wrapper.emitted('refreshResponse')).toHaveLength(1);
  });
});
