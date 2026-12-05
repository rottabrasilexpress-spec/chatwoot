<script setup>
import { computed, reactive } from 'vue';
import Message from './Message.vue';
import { MESSAGE_TYPES } from './constants.js';
import { useCamelCase } from 'dashboard/composables/useTransformKeys';
import { useMapGetter } from 'dashboard/composables/store.js';
import MessageApi from 'dashboard/api/inbox/message.js';
import { whatsappMessageDayLabel } from 'shared/helpers/timeHelper';

/**
 * Props definition for the component
 * @typedef {Object} Props
 * @property {Array} readMessages - Array of read messages
 * @property {Array} unReadMessages - Array of unread messages
 * @property {Number} currentUserId - ID of the current user
 * @property {Boolean} isAnEmailChannel - Whether this is an email channel
 * @property {Object} inboxSupportsReplyTo - Inbox reply support configuration
 * @property {Array} messages - Array of all messages [These are not in camelcase]
 */
const props = defineProps({
  currentUserId: {
    type: Number,
    required: true,
  },
  firstUnreadId: {
    type: Number,
    default: null,
  },
  isAnEmailChannel: {
    type: Boolean,
    default: false,
  },
  inboxSupportsReplyTo: {
    type: Object,
    default: () => ({ incoming: false, outgoing: false }),
  },
  messages: {
    type: Array,
    default: () => [],
  },
});

const emit = defineEmits(['retry']);

const accountLabels = useMapGetter('labels/getLabels');

const isLabelActivity = message => {
  const activity =
    message?.content_attributes?.activity ||
    message?.contentAttributes?.activity;
  if (activity?.type === 'label_changed') return true;

  // Older label activity messages were persisted before the activity marker
  // was added. Keep them out of the visible timeline as well, while leaving
  // unrelated activity messages untouched.
  const messageType = message?.message_type ?? message?.messageType;
  if (Number(messageType) !== MESSAGE_TYPES.ACTIVITY) return false;

  const content = String(message?.content || '').toLocaleLowerCase();
  if (!/\b(adicionou|removeu|added|removed)\b/.test(content)) return false;

  const labels = (accountLabels.value || [])
    .map(label => String(label?.title || '').toLocaleLowerCase())
    .filter(Boolean);

  return labels.some(label => content.includes(label));
};

const CAMEL_CASE_OPTIONS = {
  deep: true,
  stopPaths: [
    'content_attributes.translations',
    'content_attributes.whatsapp_flow_response.response_json',
  ],
};

// The conversation loads its whole history page by page. Converting every
// message again on each page handed every <Message> new props, so the list
// re-rendered completely for each page (quadratic work while opening a chat).
// Reuse the converted object while the store's message keeps the same
// top-level values; replaced or edited messages are converted again.
const camelCaseCache = new WeakMap();
const toCamelCaseMessage = message => {
  const values = Object.values(message);
  const cached = camelCaseCache.get(message);
  if (
    cached &&
    cached.values.length === values.length &&
    cached.values.every((value, index) => value === values[index])
  ) {
    return cached.result;
  }
  const result = useCamelCase(message, CAMEL_CASE_OPTIONS);
  camelCaseCache.set(message, { values, result });
  return result;
};

const allMessages = computed(() =>
  props.messages
    .filter(message => !isLabelActivity(message))
    .map(toCamelCaseMessage)
);

const startsNewDay = (index, messages) => {
  if (index === 0) return true;

  return (
    whatsappMessageDayLabel(messages[index - 1].createdAt) !==
    whatsappMessageDayLabel(messages[index].createdAt)
  );
};

const currentChat = useMapGetter('getSelectedChat');

// Cache for fetched reply messages to avoid duplicate API calls
const fetchedReplyMessages = reactive(new Map());
const pendingReplyMessages = reactive(new Set());

// Reply lookups happen once per rendered message. Keep them O(1) instead of
// scanning the full conversation for every bubble.
const messageById = computed(() => {
  const messagesById = new Map(
    allMessages.value.map(message => [message.id, message])
  );

  (currentChat.value?.messages || []).forEach(message => {
    if (!messagesById.has(message.id)) {
      messagesById.set(message.id, useCamelCase(message));
    }
  });

  Array.from(fetchedReplyMessages.entries()).forEach(([messageId, message]) => {
    messagesById.set(messageId, message);
  });

  return messagesById;
});

/**
 * Fetches a specific message from the API by trying to get messages around it
 * @param {number} messageId - The ID of the message to fetch
 * @param {number} conversationId - The ID of the conversation
 * @returns {Promise<Object|null>} - The fetched message or null if not found/error
 */
const fetchReplyMessage = async (messageId, conversationId) => {
  // Return cached result if already fetched
  if (fetchedReplyMessages.has(messageId)) {
    return fetchedReplyMessages.get(messageId);
  }
  if (pendingReplyMessages.has(messageId)) return null;

  pendingReplyMessages.add(messageId);

  try {
    const response = await MessageApi.getPreviousMessages({
      conversationId,
      before: messageId + 100,
      after: messageId - 100,
    });

    const messages = response.data?.payload || [];
    const targetMessage = messages.find(msg => msg.id === messageId);

    if (targetMessage) {
      const camelCaseMessage = useCamelCase(targetMessage);
      fetchedReplyMessages.set(messageId, camelCaseMessage);
      return camelCaseMessage;
    }

    // Cache null result to avoid repeated API calls
    fetchedReplyMessages.set(messageId, null);
    return null;
  } catch (error) {
    fetchedReplyMessages.set(messageId, null);
    return null;
  } finally {
    pendingReplyMessages.delete(messageId);
  }
};

/**
 * Determines if a message should be grouped with the next message
 * @param {Number} index - Index of the current message
 * @param {Array} searchList - Array of messages to check
 * @returns {Boolean} - Whether the message should be grouped with next
 */
const shouldGroupWithNext = (index, searchList) => {
  if (index === searchList.length - 1) return false;

  const current = searchList[index];
  const next = searchList[index + 1];

  if (next.status === 'failed') return false;

  const nextSenderId = next.senderId ?? next.sender?.id;
  const currentSenderId = current.senderId ?? current.sender?.id;
  const hasSameSender = nextSenderId === currentSenderId;

  const nextMessageType = next.messageType;
  const currentMessageType = current.messageType;

  const areBothTemplates =
    nextMessageType === MESSAGE_TYPES.TEMPLATE &&
    currentMessageType === MESSAGE_TYPES.TEMPLATE;

  if (!hasSameSender || areBothTemplates) return false;

  if (currentMessageType !== nextMessageType) return false;

  // Check if messages are in the same minute by rounding down to nearest minute
  return Math.floor(next.createdAt / 60) === Math.floor(current.createdAt / 60);
};

/**
 * Gets the message that was replied to
 * @param {Object} parentMessage - The message containing the reply reference
 * @returns {Object|null} - The message being replied to, or null if not found
 */
const getInReplyToMessage = parentMessage => {
  if (!parentMessage) return null;

  const inReplyToMessageId =
    parentMessage.contentAttributes?.inReplyTo ??
    parentMessage.content_attributes?.in_reply_to;

  if (!inReplyToMessageId) return null;

  const replyMessage = messageById.value.get(inReplyToMessageId);

  if (messageById.value.has(inReplyToMessageId)) return replyMessage;

  // If still not found and we have conversation context, fetch it
  if (!replyMessage && currentChat.value?.id) {
    fetchReplyMessage(inReplyToMessageId, currentChat.value.id);
    return null; // Let UI handle loading state
  }

  return null;
};
</script>

<template>
  <ul
    class="rotta-message-list px-4 bg-n-surface-1"
    :class="{ 'rotta-message-list--email': isAnEmailChannel }"
  >
    <slot name="beforeAll" />
    <template v-for="(message, index) in allMessages" :key="message.id">
      <slot
        v-if="firstUnreadId && message.id === firstUnreadId"
        name="unreadBadge"
      />
      <li
        v-if="startsNewDay(index, allMessages)"
        class="flex list-none justify-center py-3"
        data-testid="message-day-separator"
      >
        <span
          class="rounded-md bg-n-surface-3 px-3 py-1 text-xs font-medium text-n-slate-11 shadow-sm"
        >
          {{ whatsappMessageDayLabel(message.createdAt) }}
        </span>
      </li>
      <Message
        v-bind="message"
        :deleted-content-available="message.deletedContentAvailable"
        :is-email-inbox="isAnEmailChannel"
        :in-reply-to="getInReplyToMessage(message)"
        :group-with-next="shouldGroupWithNext(index, allMessages)"
        :inbox-supports-reply-to="inboxSupportsReplyTo"
        :current-user-id="currentUserId"
        :class="{
          'message--unread': firstUnreadId && message.id >= firstUnreadId,
          'message--read': !firstUnreadId || message.id < firstUnreadId,
        }"
        data-clarity-mask="True"
        @retry="emit('retry', message)"
      />
    </template>
    <slot name="after" />
  </ul>
</template>

<style scoped>
.rotta-message-list {
  min-width: 0;
  padding-top: 0.5rem;
  padding-bottom: 1rem;
  background-color: #efeae2;
  background-image: radial-gradient(
    circle at 20% 20%,
    rgb(91 81 67 / 5%) 0 1px,
    transparent 1px
  );
  background-size: 18px 18px;
}

.rotta-message-list :deep(.rotta-message-bubble-container) {
  margin-bottom: 0.3rem;
  transition: background-color 160ms ease;
}

.rotta-message-list :deep(.rotta-message-bubble-container.group-with-next) {
  margin-bottom: 0.1rem;
}

.rotta-message-list :deep(.rotta-message-bubble-container:hover) {
  background-color: rgb(0 0 0 / 3%);
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(.rotta-bubble-incoming) {
  color: #111b21 !important;
  background-color: #fff !important;
  box-shadow: 0 1px 1px rgb(0 0 0 / 12%);
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(.rotta-bubble-outgoing) {
  color: #111b21 !important;
  background-color: #d9fdd3 !important;
  box-shadow: 0 1px 1px rgb(0 0 0 / 12%);
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(.rotta-bubble-incoming > .text-xs),
.rotta-message-list:not(.rotta-message-list--email)
  :deep(.rotta-bubble-outgoing > .text-xs) {
  color: #667781 !important;
}

.rotta-message-list :deep(.message--unread) {
  scroll-margin-top: 1rem;
}

:global(body.dark .rotta-message-list) {
  background-color: #0b141a;
  background-image: radial-gradient(
    circle at 20% 20%,
    rgb(255 255 255 / 3%) 0 1px,
    transparent 1px
  );
}

:global(body.dark .rotta-message-list .rotta-message-bubble-container:hover) {
  background-color: rgb(255 255 255 / 3%);
}

:global(
    body.dark
      .rotta-message-list:not(.rotta-message-list--email)
      .rotta-bubble-incoming
  ) {
  color: #e9edef !important;
  background-color: #202c33 !important;
}

:global(
    body.dark
      .rotta-message-list:not(.rotta-message-list--email)
      .rotta-bubble-outgoing
  ) {
  color: #e9edef !important;
  background-color: #005c4b !important;
}

:global(
    body.dark
      .rotta-message-list:not(.rotta-message-list--email)
      .rotta-bubble-incoming
      > .text-xs
  ),
:global(
    body.dark
      .rotta-message-list:not(.rotta-message-list--email)
      .rotta-bubble-outgoing
      > .text-xs
  ) {
  color: #aebac1 !important;
}
</style>
