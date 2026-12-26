import { describe, it, beforeEach, afterEach, expect, vi } from 'vitest';
import ActionCableConnector from '../actionCable';
import { FEATURE_FLAGS } from 'dashboard/featureFlags';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { emitter } from 'shared/helpers/mitt';

vi.mock('shared/helpers/mitt', () => ({
  emitter: {
    emit: vi.fn(),
  },
}));

vi.mock('../CaioAttentionAlertAudio', () => ({
  default: { play: vi.fn() },
}));

import CaioAttentionAlertAudio from '../CaioAttentionAlertAudio';

vi.mock('dashboard/composables/useImpersonation', () => ({
  useImpersonation: () => ({
    isImpersonating: { value: false },
  }),
}));

global.chatwootConfig = {
  websocketURL: 'wss://test.chatwoot.com',
};

const mockRetryJitter = value =>
  vi.spyOn(Math, 'random').mockReturnValue(value);

describe('ActionCableConnector - Copilot Tests', () => {
  let store;
  let actionCable;
  let mockDispatch;
  let mockCommit;

  beforeEach(() => {
    vi.clearAllMocks();
    mockDispatch = vi.fn();
    mockCommit = vi.fn();
    store = {
      $store: {
        dispatch: mockDispatch,
        commit: mockCommit,
        getters: {
          getCurrentAccountId: 1,
          'accounts/isFeatureEnabledonAccount': vi.fn(() => true),
        },
      },
    };

    actionCable = ActionCableConnector.init(store.$store, 'test-token');
  });

  afterEach(() => {
    clearTimeout(actionCable.statsTimer);
    vi.restoreAllMocks();
    vi.clearAllTimers();
    vi.useRealTimers();
  });
  describe('copilot event handlers', () => {
    it('should register the copilot.message.created event handler', () => {
      expect(Object.keys(actionCable.events)).toContain(
        'copilot.message.created'
      );
      expect(actionCable.events['copilot.message.created']).toBe(
        actionCable.onCopilotMessageCreated
      );
    });

    it('should handle the copilot.message.created event through the ActionCable system', () => {
      const copilotData = {
        id: 2,
        content: 'This is a copilot message from ActionCable',
        conversation_id: 456,
        created_at: '2025-05-27T15:58:04-06:00',
        account_id: 1,
      };
      actionCable.onReceived({
        event: 'copilot.message.created',
        data: copilotData,
      });
      expect(mockDispatch).toHaveBeenCalledWith(
        'copilotMessages/upsert',
        copilotData
      );
    });
  });

  describe('private Caio Atenção event', () => {
    const event = {
      account_id: 1,
      recipient_user_id: 9,
      alert_id: 'alert-1',
      conversation_id: 42,
      inbox_id: 7,
      label: 'caio-atencao',
    };

    beforeEach(() => {
      store.$store.getters.getCurrentUserID = 9;
      mockDispatch.mockResolvedValue(true);
    });

    it('registers and dispatches the private event to the configured user', async () => {
      expect(actionCable.events['conversation.caio_attention_added']).toBe(
        actionCable.onCaioAttentionAdded
      );

      actionCable.onReceived({
        event: 'conversation.caio_attention_added',
        data: event,
      });
      await Promise.resolve();

      expect(mockDispatch).toHaveBeenCalledWith(
        'caioAttentionAlerts/receive',
        event
      );
      expect(CaioAttentionAlertAudio.play).toHaveBeenCalledTimes(1);
    });

    it('does not dispatch an event addressed to another user', () => {
      actionCable.onReceived({
        event: 'conversation.caio_attention_added',
        data: { ...event, recipient_user_id: 10 },
      });

      expect(mockDispatch).not.toHaveBeenCalledWith(
        'caioAttentionAlerts/receive',
        expect.anything()
      );
      expect(CaioAttentionAlertAudio.play).not.toHaveBeenCalled();
    });
  });

  describe('archived customer message alert', () => {
    const archivedMessage = {
      id: 123,
      account_id: 1,
      conversation_id: 42,
      created_at: 1710000000,
      message_type: 0,
      content: 'Quero retomar o orçamento.',
      conversation: {
        status: 'resolved',
        rotta_archived: true,
        labels: ['arquivado'],
        display_id: 42,
        inbox_id: 7,
        last_activity_at: 1710000000,
      },
      sender: {
        type: 'Contact',
        name: 'Cliente de teste',
      },
    };

    it('shows an actionable warning and refreshes the archived unread badge', () => {
      actionCable.notifyArchivedCustomerMessage(archivedMessage);

      expect(emitter.emit).toHaveBeenCalledWith(
        'newToastMessage',
        expect.objectContaining({
          message: expect.stringContaining('Cliente de teste'),
          action: expect.objectContaining({
            type: 'link',
            to: expect.objectContaining({
              name: 'archived_conversation',
              params: expect.objectContaining({ conversationId: 42 }),
            }),
          }),
        })
      );
      expect(mockDispatch).toHaveBeenCalledWith('conversationUnreadCounts/get');
    });

    it('does not warn for outgoing messages or active conversations', () => {
      actionCable.notifyArchivedCustomerMessage({
        ...archivedMessage,
        message_type: 1,
      });
      actionCable.notifyArchivedCustomerMessage({
        ...archivedMessage,
        conversation: {
          ...archivedMessage.conversation,
          status: 'open',
          rotta_archived: false,
          labels: [],
        },
      });

      expect(emitter.emit).not.toHaveBeenCalledWith(
        'newToastMessage',
        expect.anything()
      );
    });

    it('warns from the archived label even if a stale event omits the status marker', () => {
      actionCable.notifyArchivedCustomerMessage({
        ...archivedMessage,
        conversation: {
          ...archivedMessage.conversation,
          status: 'open',
          rotta_archived: false,
          labels: ['[1] Arquivado'],
        },
      });

      expect(emitter.emit).toHaveBeenCalledWith(
        'newToastMessage',
        expect.objectContaining({
          message: expect.stringContaining('Cliente de teste'),
        })
      );
    });
  });

  describe('archived conversation list isolation', () => {
    it('removes an archived conversation from the active list on a realtime update', () => {
      actionCable.app.$router = {
        currentRoute: { value: { name: 'home' } },
      };

      actionCable.onConversationUpdated({
        id: 42,
        status: 'resolved',
        labels: ['arquivado'],
      });

      expect(mockCommit).toHaveBeenCalledWith('DELETE_CONVERSATION', 42);
      expect(mockDispatch).not.toHaveBeenCalledWith(
        'updateConversation',
        expect.anything()
      );
    });

    it('keeps archived conversations visible inside the archived route', () => {
      const router = {
        currentRoute: { value: { name: 'archived_conversation' } },
      };
      actionCable = ActionCableConnector.init(
        store.$store,
        'test-token',
        router
      );
      const conversation = {
        id: 42,
        account_id: 1,
        status: 'resolved',
        labels: ['arquivado'],
      };

      actionCable.onReceived({
        event: 'conversation.updated',
        data: conversation,
      });

      expect(mockCommit).not.toHaveBeenCalledWith('DELETE_CONVERSATION', 42);
      expect(mockDispatch).toHaveBeenCalledWith(
        'updateConversation',
        conversation
      );

      router.currentRoute.value.name = 'home';
      actionCable.onReceived({
        event: 'conversation.status_changed',
        data: conversation,
      });
      expect(mockCommit).toHaveBeenCalledWith('DELETE_CONVERSATION', 42);
    });
  });

  describe('conversation unread count event handlers', () => {
    it('should register the conversation.unread_count_changed event handler', () => {
      expect(Object.keys(actionCable.events)).toContain(
        'conversation.unread_count_changed'
      );
      expect(actionCable.events['conversation.unread_count_changed']).toBe(
        actionCable.onConversationUnreadCountChanged
      );
    });

    it('should refetch unread counts when unread count changes', () => {
      vi.useFakeTimers();
      vi.setSystemTime(new Date('2026-01-01T00:00:00Z'));
      mockRetryJitter(0.5);

      actionCable.onReceived({
        event: 'conversation.unread_count_changed',
        data: { account_id: 1 },
      });

      expect(mockDispatch).toHaveBeenCalledWith('conversationUnreadCounts/get');

      vi.advanceTimersByTime(37499);
      expect(mockDispatch).toHaveBeenCalledTimes(1);

      vi.advanceTimersByTime(1);
      expect(mockDispatch).toHaveBeenCalledTimes(2);
      expect(mockDispatch).toHaveBeenLastCalledWith(
        'conversationUnreadCounts/get'
      );
    });

    it('does not retry unread count changes when filtered counts are disabled', () => {
      vi.useFakeTimers();
      vi.setSystemTime(new Date('2026-01-01T00:00:00Z'));
      store.$store.getters[
        'accounts/isFeatureEnabledonAccount'
      ].mockImplementation(
        (_, featureFlag) =>
          featureFlag === FEATURE_FLAGS.CONVERSATION_UNREAD_COUNTS
      );

      actionCable.onReceived({
        event: 'conversation.unread_count_changed',
        data: { account_id: 1 },
      });

      expect(mockDispatch).toHaveBeenCalledTimes(1);

      vi.advanceTimersByTime(45000);
      expect(mockDispatch).toHaveBeenCalledTimes(1);
    });

    it('delays unread count refetch when a conversation is mentioned', () => {
      vi.useFakeTimers();
      vi.setSystemTime(new Date('2026-01-01T00:00:00Z'));

      const conversation = { id: 1, account_id: 1 };

      actionCable.onReceived({
        event: 'conversation.mentioned',
        data: conversation,
      });

      expect(mockDispatch).toHaveBeenCalledWith('addMentions', conversation);
      expect(mockDispatch).not.toHaveBeenCalledWith(
        'conversationUnreadCounts/get'
      );

      vi.advanceTimersByTime(4999);
      expect(mockDispatch).not.toHaveBeenCalledWith(
        'conversationUnreadCounts/get'
      );

      vi.advanceTimersByTime(1);
      expect(mockDispatch).toHaveBeenCalledWith('conversationUnreadCounts/get');
    });

    it('does not schedule mention unread count fetches when filtered counts are disabled', () => {
      vi.useFakeTimers();
      store.$store.getters[
        'accounts/isFeatureEnabledonAccount'
      ].mockImplementation(
        (_, featureFlag) =>
          featureFlag === FEATURE_FLAGS.CONVERSATION_UNREAD_COUNTS
      );

      const conversation = { id: 1, account_id: 1 };

      actionCable.onReceived({
        event: 'conversation.mentioned',
        data: conversation,
      });

      expect(mockDispatch).toHaveBeenCalledWith('addMentions', conversation);

      vi.advanceTimersByTime(45000);
      expect(mockDispatch).not.toHaveBeenCalledWith(
        'conversationUnreadCounts/get'
      );
    });

    it('retries mentioned unread counts after the backend refresh window', () => {
      vi.useFakeTimers();
      vi.setSystemTime(new Date('2026-01-01T00:00:00Z'));
      mockRetryJitter(0.5);

      actionCable.onReceived({
        event: 'conversation.mentioned',
        data: { id: 1, account_id: 1 },
      });

      const unreadCountFetches = () =>
        mockDispatch.mock.calls.filter(
          ([action]) => action === 'conversationUnreadCounts/get'
        );

      vi.advanceTimersByTime(5000);
      expect(unreadCountFetches()).toHaveLength(1);

      vi.advanceTimersByTime(32499);
      expect(unreadCountFetches()).toHaveLength(1);

      vi.advanceTimersByTime(1);
      expect(unreadCountFetches()).toHaveLength(2);
    });

    it('reschedules mentioned unread count retries for later invalidations', () => {
      vi.useFakeTimers();
      vi.setSystemTime(new Date('2026-01-01T00:00:00Z'));
      mockRetryJitter(0);

      const unreadCountFetches = () =>
        mockDispatch.mock.calls.filter(
          ([action]) => action === 'conversationUnreadCounts/get'
        );

      actionCable.onReceived({
        event: 'conversation.mentioned',
        data: { id: 1, account_id: 1 },
      });

      vi.advanceTimersByTime(5000);
      expect(unreadCountFetches()).toHaveLength(1);

      vi.advanceTimersByTime(10000);
      actionCable.onReceived({
        event: 'conversation.mentioned',
        data: { id: 1, account_id: 1 },
      });

      vi.advanceTimersByTime(5000);
      expect(unreadCountFetches()).toHaveLength(2);

      vi.advanceTimersByTime(10000);
      expect(unreadCountFetches()).toHaveLength(2);

      vi.advanceTimersByTime(15000);
      expect(unreadCountFetches()).toHaveLength(3);
    });

    it('refetches filtered unread counts after account cache invalidation', () => {
      vi.useFakeTimers();
      vi.setSystemTime(new Date('2026-01-01T00:00:00Z'));
      mockRetryJitter(0.5);

      const cacheKeys = {
        label: 'label-key',
        inbox: 'inbox-key',
        team: 'team-key',
      };
      const unreadCountFetches = () =>
        mockDispatch.mock.calls.filter(
          ([action]) => action === 'conversationUnreadCounts/get'
        );

      actionCable.onReceived({
        event: 'account.cache_invalidated',
        data: { account_id: 1, cache_keys: cacheKeys },
      });

      expect(mockDispatch).toHaveBeenCalledWith('labels/revalidate', {
        newKey: cacheKeys.label,
      });
      expect(mockDispatch).toHaveBeenCalledWith('inboxes/revalidate', {
        newKey: cacheKeys.inbox,
      });
      expect(mockDispatch).toHaveBeenCalledWith('teams/revalidate', {
        newKey: cacheKeys.team,
      });
      expect(unreadCountFetches()).toHaveLength(1);

      vi.advanceTimersByTime(37499);
      expect(unreadCountFetches()).toHaveLength(1);

      vi.advanceTimersByTime(1);
      expect(unreadCountFetches()).toHaveLength(2);
    });

    it('does not refetch unread counts after cache invalidation when filtered counts are disabled', () => {
      vi.useFakeTimers();
      store.$store.getters[
        'accounts/isFeatureEnabledonAccount'
      ].mockImplementation(
        (_, featureFlag) =>
          featureFlag === FEATURE_FLAGS.CONVERSATION_UNREAD_COUNTS
      );

      actionCable.onReceived({
        event: 'account.cache_invalidated',
        data: {
          account_id: 1,
          cache_keys: {
            label: 'label-key',
            inbox: 'inbox-key',
            team: 'team-key',
          },
        },
      });

      expect(mockDispatch).not.toHaveBeenCalledWith(
        'conversationUnreadCounts/get'
      );

      vi.advanceTimersByTime(45000);
      expect(mockDispatch).not.toHaveBeenCalledWith(
        'conversationUnreadCounts/get'
      );
    });

    it('does not refetch unread counts when unread count feature is disabled', () => {
      store.$store.getters[
        'accounts/isFeatureEnabledonAccount'
      ].mockReturnValue(false);

      actionCable.onReceived({
        event: 'conversation.unread_count_changed',
        data: { account_id: 1 },
      });

      expect(mockDispatch).not.toHaveBeenCalledWith(
        'conversationUnreadCounts/get'
      );
    });

    it('should throttle unread count refetches for repeated events', () => {
      vi.useFakeTimers();
      vi.setSystemTime(new Date('2026-01-01T00:00:00Z'));

      actionCable.onReceived({
        event: 'conversation.unread_count_changed',
        data: { account_id: 1 },
      });
      actionCable.onReceived({
        event: 'conversation.unread_count_changed',
        data: { account_id: 1 },
      });
      actionCable.onReceived({
        event: 'conversation.unread_count_changed',
        data: { account_id: 1 },
      });

      expect(mockDispatch).toHaveBeenCalledTimes(1);

      vi.advanceTimersByTime(999);
      expect(mockDispatch).toHaveBeenCalledTimes(1);

      vi.advanceTimersByTime(1);
      expect(mockDispatch).toHaveBeenCalledTimes(2);
      expect(mockDispatch).toHaveBeenLastCalledWith(
        'conversationUnreadCounts/get'
      );
    });

    it('clears pending unread count refetch before immediate refetch', () => {
      vi.useFakeTimers();
      vi.setSystemTime(new Date('2026-01-01T00:00:00Z'));

      actionCable.onReceived({
        event: 'conversation.unread_count_changed',
        data: { account_id: 1 },
      });

      vi.advanceTimersByTime(500);
      actionCable.onReceived({
        event: 'conversation.unread_count_changed',
        data: { account_id: 1 },
      });

      vi.setSystemTime(new Date('2026-01-01T00:00:06Z'));
      actionCable.onReceived({
        event: 'conversation.unread_count_changed',
        data: { account_id: 1 },
      });

      expect(mockDispatch).toHaveBeenCalledTimes(2);

      vi.advanceTimersByTime(4000);
      expect(mockDispatch).toHaveBeenCalledTimes(2);
    });
  });

  describe('conversation update event handlers', () => {
    it('refreshes the Rotta follow-up queue from realtime conversation updates', () => {
      const conversation = {
        id: 206,
        account_id: 1,
        labels: ['primeiro-contato'],
        previous_changes: {
          label_list: [[], ['primeiro-contato']],
        },
      };

      actionCable.onReceived({
        event: 'conversation.updated',
        data: conversation,
      });

      expect(mockDispatch).toHaveBeenCalledWith(
        'updateConversation',
        conversation
      );
      expect(mockDispatch).toHaveBeenCalledWith('labels/get', {
        forceNetwork: true,
      });
      expect(emitter.emit).toHaveBeenCalledWith(
        BUS_EVENTS.ROTTA_FOLLOW_UP_REFRESH,
        conversation
      );
    });

    it('retries the label catalog after the label transaction settles', () => {
      vi.useFakeTimers();
      const conversation = {
        id: 206,
        account_id: 1,
        previous_changes: {
          label_list: [[], ['primeiro-contato']],
        },
      };

      actionCable.onReceived({
        event: 'conversation.updated',
        data: conversation,
      });

      expect(
        mockDispatch.mock.calls.filter(([action]) => action === 'labels/get')
      ).toHaveLength(1);

      vi.advanceTimersByTime(600);

      expect(
        mockDispatch.mock.calls.filter(([action]) => action === 'labels/get')
      ).toHaveLength(2);
      expect(mockDispatch).toHaveBeenLastCalledWith('labels/get', {
        forceNetwork: true,
      });
    });

    it('does not refresh the Rotta follow-up queue for unrelated updates', () => {
      const conversation = {
        id: 206,
        account_id: 1,
        previous_changes: { waiting_since: [null, '2026-01-01T00:00:00Z'] },
      };

      actionCable.onReceived({
        event: 'conversation.updated',
        data: conversation,
      });

      expect(emitter.emit).not.toHaveBeenCalledWith(
        BUS_EVENTS.ROTTA_FOLLOW_UP_REFRESH,
        conversation
      );
    });
  });
});
