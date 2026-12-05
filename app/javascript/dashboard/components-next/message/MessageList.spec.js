import { mount } from '@vue/test-utils';
import { ref } from 'vue';
import { describe, expect, it, vi } from 'vitest';
import MessageList from './MessageList.vue';

const MessageStub = {
  name: 'Message',
  props: ['deletedContentAvailable'],
  template: '<div data-test="message-stub" />',
};

vi.mock('dashboard/composables/store.js', () => ({
  useMapGetter: key => {
    if (key === 'labels/getLabels') return ref([]);
    return ref(null);
  },
}));

describe('MessageList', () => {
  it('passes the retained deleted-content availability to each message', () => {
    const wrapper = mount(MessageList, {
      props: {
        currentUserId: 7,
        messages: [
          {
            id: 41,
            message_type: 0,
            created_at: 1_723_456_789,
            content: 'This message was deleted',
            content_attributes: { deleted: true },
            deleted_content_available: true,
          },
        ],
      },
      global: {
        stubs: { Message: MessageStub },
      },
    });

    expect(wrapper.get('[data-test="message-stub"]').exists()).toBe(true);
    expect(
      wrapper.findComponent(MessageStub).props('deletedContentAvailable')
    ).toBe(true);
  });

  it('does not re-render loaded messages when older history is prepended', async () => {
    // The conversation view loads the whole history page by page. Each page
    // must only render its own messages, not the ones already on screen.
    const updates = new Map();
    const CountingMessage = {
      name: 'Message',
      inheritAttrs: false,
      props: ['id', 'content'],
      // Mirrors Message.vue, which declares the retry event.
      emits: ['retry'],
      updated() {
        updates.set(this.id, (updates.get(this.id) || 0) + 1);
      },
      template: '<div data-test="message-stub">{{ content }}</div>',
    };
    const buildMessage = id => ({
      id,
      message_type: 0,
      created_at: 1_723_456_789 + id,
      content: `message ${id}`,
      content_attributes: { in_reply_to: null },
      sender: { id: 3, name: 'Cliente' },
    });
    const latest = [21, 22, 23].map(buildMessage);
    const wrapper = mount(MessageList, {
      props: { currentUserId: 7, messages: latest },
      global: { stubs: { Message: CountingMessage } },
    });

    await wrapper.setProps({
      messages: [...[18, 19, 20].map(buildMessage), ...latest],
    });

    expect(wrapper.findAll('[data-test="message-stub"]')).toHaveLength(6);
    expect([21, 22, 23].map(id => updates.get(id) || 0)).toEqual([0, 0, 0]);
  });

  it('re-renders a message whose data changed', async () => {
    const CountingMessage = {
      name: 'Message',
      props: ['id', 'status'],
      template: '<div data-test="message-stub">{{ status }}</div>',
    };
    const message = {
      id: 30,
      message_type: 1,
      created_at: 1_723_456_789,
      content: 'Olá',
      status: 'sent',
    };
    const wrapper = mount(MessageList, {
      props: { currentUserId: 7, messages: [message] },
      global: { stubs: { Message: CountingMessage } },
    });

    await wrapper.setProps({ messages: [{ ...message, status: 'read' }] });

    expect(wrapper.get('[data-test="message-stub"]').text()).toBe('read');
  });
});
