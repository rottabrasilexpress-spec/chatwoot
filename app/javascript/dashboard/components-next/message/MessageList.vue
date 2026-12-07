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
    class="rotta-message-list bg-n-surface-1 px-2.5 sm:px-3"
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
          class="rounded-lg bg-white/95 px-3 py-1 text-xs font-medium text-n-slate-11 shadow-[0_1px_0.5px_rgb(11_20_26/0.13)] dark:bg-n-solid-3"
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
/* Rotta thread: a calm paper canvas where only the bubbles carry tone.
   Incoming = white with a hairline, ours = a light Rotta-blue tint, both
   with ink text so long quotes stay easy to read. No shadows. */
.rotta-message-list {
  min-width: 0;
  padding-top: 0.75rem;
  padding-bottom: 1rem;
  /* Soft pastel canvas, like WhatsApp light: bubbles read as paper on it. */
  background-color: #efeae2;
}

.rotta-message-list :deep(.rotta-message-bubble-container) {
  margin-bottom: 0.5rem;
}

.rotta-message-list :deep(.rotta-message-bubble-container.group-with-next) {
  margin-bottom: 0.125rem;
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(:is(.rotta-bubble-incoming, .rotta-bubble-outgoing)) {
  color: rgb(var(--slate-12)) !important;
  line-height: 1.5;
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(.rotta-bubble-incoming) {
  background-color: #fff !important;
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(.rotta-bubble-outgoing) {
  background-color: #d9fdd3 !important;
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(.rotta-bubble-incoming > .text-xs),
.rotta-message-list:not(.rotta-message-list--email)
  :deep(.rotta-bubble-outgoing > .text-xs) {
  color: rgb(var(--slate-10)) !important;
  font-variant-numeric: tabular-nums;
}

/* Shape, as in WhatsApp: soft 12px corners on every bubble, and a small
   tail on the first bubble of each run from the same sender (top corner
   on the sender's side). Bubbles outlined by a label colour skip the tail
   so the outline stays closed. */
.rotta-message-list:not(.rotta-message-list--email)
  :deep(:is(.left-bubble, .right-bubble)) {
  position: relative;
  border-radius: 12px;
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(
    .message-bubble-container:not(.group-with-next + .message-bubble-container)
      .rotta-message-bubble-shell:not(.rotta-message-bubble-shell--label-border)
      > :is(.left-bubble, .right-bubble)
  ) {
  border-start-start-radius: 0;
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(
    .message-bubble-container:not(.group-with-next + .message-bubble-container)
      .rotta-message-bubble-shell:not(.rotta-message-bubble-shell--label-border)
      > .right-bubble
  ) {
  border-start-start-radius: 12px;
  border-start-end-radius: 0;
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(
    .message-bubble-container:not(.group-with-next + .message-bubble-container)
      .rotta-message-bubble-shell:not(.rotta-message-bubble-shell--label-border)
      > :is(.left-bubble, .right-bubble)::before
  ) {
  position: absolute;
  top: 0;
  width: 8px;
  height: 13px;
  content: '';
  background-color: inherit;
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(
    .message-bubble-container:not(.group-with-next + .message-bubble-container)
      .rotta-message-bubble-shell:not(.rotta-message-bubble-shell--label-border)
      > .left-bubble::before
  ) {
  left: -8px;
  clip-path: polygon(0 0, 100% 0, 100% 100%);
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(
    .message-bubble-container:not(.group-with-next + .message-bubble-container)
      .rotta-message-bubble-shell:not(.rotta-message-bubble-shell--label-border)
      > .right-bubble::before
  ) {
  right: -8px;
  clip-path: polygon(0 0, 100% 0, 0 100%);
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(
    .rotta-message-bubble-shell:not(.rotta-message-bubble-shell--label-border)
      > .rotta-bubble-incoming
  ) {
  box-shadow: 0 1px 0.5px rgb(11 20 26 / 0.13);
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(
    .rotta-message-bubble-shell:not(.rotta-message-bubble-shell--label-border)
      > .rotta-bubble-outgoing
  ) {
  box-shadow: 0 1px 0.5px rgb(11 20 26 / 0.13);
}

/* Documents: the card fills the bubble with an even 4px frame and the time
   sits under it on the right, like WhatsApp. */
.rotta-message-list:not(.rotta-message-list--email)
  :deep([data-bubble-name='document'] > .text-xs:last-child) {
  justify-content: flex-end;
  margin-top: 0.1875rem;
  padding: 0 0.375rem 0.0625rem;
}

/* Lets wide bubbles (voice notes) size themselves to the chat column. */
.rotta-message-list {
  container-type: inline-size;
}

/* Voice notes: time and ticks on the duration line, bottom right, as on
   WhatsApp (only when nothing is shown under the player). */
.rotta-message-list
  :deep(
    [data-bubble-name='audio']:has(> .rotta-audio--compact)
      > .text-xs:last-child
  ) {
  justify-content: flex-end;
  margin-top: -1.375rem;
  position: relative;
  /* The row spans the whole bubble: only its time and ticks take clicks, so
     it never covers the Transcrever button under it. */
  pointer-events: none;
}

.rotta-message-list
  :deep(
    [data-bubble-name='audio']:has(> .rotta-audio--compact)
      > .text-xs:last-child
      > *
  ) {
  pointer-events: auto;
}

/* Photos: the time sits on the picture, white on a soft dark fade. */
.rotta-message-list:not(.rotta-message-list--email)
  :deep([data-bubble-name='image'] > .text-xs:last-child) {
  position: absolute;
  right: 3px;
  bottom: 3px;
  z-index: 1;
  margin: 0;
  padding: 1.25rem 0.5rem 0.3rem 2rem;
  color: #fff !important;
  background: radial-gradient(
    at bottom right,
    rgb(11 20 26 / 0.5),
    transparent 70%
  );
  border-bottom-right-radius: 9px;
  pointer-events: none;
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep([data-bubble-name='image'] > .text-xs:last-child *) {
  color: #fff !important;
}

.rotta-message-list :deep(.message--unread) {
  scroll-margin-top: 1rem;
}

:global(body.dark .rotta-message-list) {
  background-color: rgb(var(--slate-1));
}

:global(
    body.dark
      .rotta-message-list:not(.rotta-message-list--email)
      .rotta-bubble-incoming
  ) {
  background-color: rgb(var(--slate-3)) !important;
}

:global(
    body.dark
      .rotta-message-list:not(.rotta-message-list--email)
      .rotta-bubble-outgoing
  ) {
  background-color: rgb(39 129 246 / 0.22) !important;
}
</style>
