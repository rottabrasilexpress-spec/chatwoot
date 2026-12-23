import { shallowMount } from '@vue/test-utils';
import { createStore } from 'vuex';
import ConversationCard from '../ConversationCard.vue';

const defaultChat = {
  id: 1,
  labels: [],
  messages: [],
  priority: null,
  unread_count: 0,
  timestamp: 1700000000,
  created_at: 1700000000,
};

let typing = [];
const mountComponent = (chat, currentContact = {}, stubs = {}) =>
  shallowMount(ConversationCard, {
    props: {
      chat: { ...defaultChat, ...chat },
      currentContact: {
        name: 'Jane Doe',
        thumbnail: '',
        availability_status: 'offline',
        ...currentContact,
      },
      inbox: { id: 1 },
    },
    global: {
      plugins: [
        createStore({
          modules: {
            labels: {
              namespaced: true,
              getters: { getLabels: () => [] },
            },
            conversationTypingStatus: {
              namespaced: true,
              getters: { getUserList: () => () => typing },
            },
          },
        }),
      ],
      stubs: {
        'fluent-icon': true,
        ...stubs,
      },
    },
  });

describe('ConversationCard', () => {
  afterEach(() => {
    typing = [];
  });

  it('says the client is typing, and not when a colleague is', () => {
    typing = [{ id: 1, name: 'Caio', type: 'user' }];
    expect(mountComponent({}).text()).not.toContain('TYPING');
    typing = [{ id: 2, name: 'Vanessa', type: 'contact' }];
    expect(mountComponent({}).text()).toContain('TYPING.SHORT');
  });

  it('does not reserve the labels row when only a persisted SLA policy id is present', () => {
    const wrapper = mountComponent({ sla_policy_id: 1, applied_sla: null });

    expect(wrapper.findComponent({ name: 'CardLabels' }).exists()).toBe(false);
  });

  it('shows the labels row when an active applied SLA is present', () => {
    const wrapper = mountComponent({
      sla_policy_id: 1,
      applied_sla: { id: 1 },
    });

    expect(wrapper.findComponent({ name: 'CardLabels' }).exists()).toBe(true);
  });

  it('does not reserve the labels row when the contact is blocked', () => {
    const wrapper = mountComponent(
      {
        sla_policy_id: 1,
        applied_sla: { id: 1 },
      },
      { blocked: true }
    );

    expect(wrapper.findComponent({ name: 'CardLabels' }).exists()).toBe(false);
  });

  describe('when the client came back from the archive into Caio Atenção', () => {
    const labelsWithBefore = {
      CardLabels: { template: '<div><slot name="before" /></div>' },
    };
    const recoveredChat = labels => ({
      labels,
      additional_attributes: {
        rotta_caio_attention: {
          recovered_from_archive: true,
          archived_at: '2026-12-01T12:00:00Z',
          applied_at: '2026-12-08T17:26:00Z',
        },
      },
    });

    it('shows the compact recovered badge beside the labels', () => {
      const wrapper = mountComponent(
        recoveredChat(['caio-atencao']),
        {},
        labelsWithBefore
      );
      const badge = wrapper.findComponent({
        name: 'RottaArchiveRecoveryBadge',
      });

      expect(badge.exists()).toBe(true);
      expect(badge.props('compact')).toBe(true);
      expect(wrapper.findComponent({ name: 'SLACardLabel' }).exists()).toBe(
        false
      );
    });

    it('drops the badge once Caio Atenção was removed', () => {
      const wrapper = mountComponent(
        recoveredChat(['kelvin']),
        {},
        labelsWithBefore
      );

      expect(
        wrapper.findComponent({ name: 'RottaArchiveRecoveryBadge' }).exists()
      ).toBe(false);
    });
  });

  it('offers the move route only for closed clients', () => {
    const closed = mountComponent({ labels: ['clientes-fechados'] });
    const open = mountComponent({ labels: ['kelvin'] });

    ['MoveRouteHoverCard', 'MoveRouteLine'].forEach(name => {
      expect(closed.findComponent({ name }).exists()).toBe(true);
      expect(open.findComponent({ name }).exists()).toBe(false);
    });
  });

  it('shows and hides the move route as the label is applied and removed', async () => {
    const wrapper = mountComponent({ labels: ['kelvin'] });
    const shown = () =>
      wrapper.findComponent({ name: 'MoveRouteHoverCard' }).exists();

    await wrapper.setProps({
      chat: { ...defaultChat, labels: ['clientes-fechados'] },
    });
    expect(shown()).toBe(true);
    await wrapper.setProps({ chat: { ...defaultChat, labels: ['kelvin'] } });
    expect(shown()).toBe(false);
  });

  it('opens the contact profile without selecting the conversation', async () => {
    const wrapper = mountComponent({});

    await wrapper.find('.rotta-contact-avatar').trigger('click');

    expect(wrapper.emitted('openContact')).toHaveLength(1);
    expect(wrapper.emitted('selectConversation')).toBeUndefined();
  });

  it('does not reveal selection when hovering until bulk selection is active', async () => {
    const wrapper = mountComponent({});

    await wrapper.find('.rotta-contact-avatar').trigger('mouseenter');
    expect(wrapper.find('.rotta-conversation-select').exists()).toBe(false);

    await wrapper.setProps({ selectionModeActive: true });
    expect(wrapper.find('.rotta-conversation-select').exists()).toBe(true);
  });

  it('falls back to the WhatsApp phone number when the contact has no name', () => {
    const wrapper = mountComponent(
      {
        meta: { sender: { phone_number: '+5511965927865' } },
      },
      { name: undefined }
    );

    expect(
      wrapper.findComponent({ name: 'PickupContactName' }).props('name')
    ).toBe('+5511965927865');
    expect(wrapper.find('.rotta-contact-avatar').attributes('aria-label')).toBe(
      'Abrir perfil de +5511965927865'
    );
  });
});
