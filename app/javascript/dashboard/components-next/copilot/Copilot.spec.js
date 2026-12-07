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

  it('shows the review and the questions as two tabs, never two scrolls at once', async () => {
    const wrapper = shallowMount(Copilot, {
      props: {
        conversationInboxType: 'Channel::Api',
        conversationAiMode: true,
        conversationId: 7,
        briefVersion: 'v1',
      },
      slots: { 'automatic-brief': '<div data-test-brief>Reajuste</div>' },
    });
    const analysisTab = wrapper.get('#rotta-ai-tab-analysis');
    const analysis = () => wrapper.get('#rotta-ai-analysis').element;
    const questions = () => wrapper.get('#rotta-ai-questions').element;

    expect(analysisTab.attributes('aria-selected')).toBe('true');
    expect(analysis().style.display).toBe('');
    expect(questions().style.display).toBe('none');

    wrapper
      .findComponent({ name: 'CopilotInput' })
      .vm.$emit('send', 'Pendências?');
    await wrapper.vm.$nextTick();
    expect(wrapper.emitted('sendMessage')).toHaveLength(1);
    expect(analysis().style.display).toBe('none');
    expect(questions().style.display).toBe('');

    await wrapper.setProps({ briefVersion: 'v2' });
    expect(wrapper.find('.rotta-ai-tab__dot').exists()).toBe(true);

    await analysisTab.trigger('click');
    expect(analysis().style.display).toBe('');
    expect(wrapper.find('.rotta-ai-tab__dot').exists()).toBe(false);
  });

  it('starts the questions with the shortcuts when there is no review', async () => {
    const wrapper = shallowMount(Copilot, {
      props: {
        conversationInboxType: 'Channel::Api',
        conversationAiMode: true,
        conversationId: 7,
      },
    });

    expect(wrapper.find('[role="tablist"]').exists()).toBe(false);
    const items = wrapper.findAll('.rotta-ai-start__item');
    expect(items).toHaveLength(3);
    await items[0].trigger('click');
    expect(wrapper.emitted('sendMessage')[0][0]).toMatchObject({
      mode: 'pending',
    });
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
