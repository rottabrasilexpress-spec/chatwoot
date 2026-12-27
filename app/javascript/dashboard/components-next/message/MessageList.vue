<script setup>
import { computed, reactive } from 'vue';
import Message from './Message.vue';
import { MESSAGE_TYPES } from './constants.js';
import { isViewOnceNotice } from './helpers/messageContent';
import { useCamelCase } from 'dashboard/composables/useTransformKeys';
import { useMapGetter } from 'dashboard/composables/store.js';
import MessageApi from 'dashboard/api/inbox/message.js';
import {
  foldReactionMessages,
  unfoldQuotedReplies,
  groupMessagesByDay,
  messageDayKey,
} from './helpers/rottaMessageUi';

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

const labelTitles = computed(() =>
  (accountLabels.value || [])
    .map(label => String(label?.title || '').toLocaleLowerCase())
    .filter(Boolean)
);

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

  return labelTitles.value.some(label => content.includes(label));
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

// Uazapi reports one "view once" item twice (the error event and the
// message itself): keep the first notice from the same person.
const dropRepeatedViewOnce = messages => {
  let last = null;
  return messages.filter(message => {
    if (!isViewOnceNotice(message?.content)) return true;
    const sender = message?.sender?.id ?? message?.sender_id ?? '';
    const at = Number(message?.created_at) || 0;
    const repeated =
      last && last.sender === sender && Math.abs(at - last.at) <= 120;
    last = { sender, at };
    return !repeated;
  });
};

const allMessages = computed(() =>
  unfoldQuotedReplies(
    foldReactionMessages(
      dropRepeatedViewOnce(
        props.messages.filter(message => !isLabelActivity(message))
      ).map(toCamelCaseMessage)
    )
  )
);

// One group per day, so each day's pill can stay pinned to the top while
// its messages scroll by (WhatsApp) and hand over to the next day's pill.
const dayGroups = computed(() => groupMessagesByDay(allMessages.value));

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
  if (Boolean(next.private) !== Boolean(current.private)) return false;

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

  // The day pill breaks a run: the last bubble of a day keeps its own tail.
  if (messageDayKey(current.createdAt) !== messageDayKey(next.createdAt)) {
    return false;
  }

  // WhatsApp keeps a run from one sender together however far apart the
  // messages are. Every bubble keeps its own
  // time, so grouping only tightens spacing and drops the repeated tail.
  return true;
};

// The same card object while the quote is the same, or the bubble would be
// drawn again on every change of the list.
const quoteCards = new WeakMap();
const quoteCard = quote => {
  if (!quoteCards.has(quote)) {
    quoteCards.set(quote, { content: quote.content, senderName: quote.author });
  }
  return quoteCards.get(quote);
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

  // A quoted WhatsApp reply whose original is not loaded: show the quote text.
  const quote = parentMessage.contentAttributes?.rottaQuote;
  if (!inReplyToMessageId && quote) return quoteCard(quote);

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

// Pressing inside text that is already selected makes the browser drag the
// letters instead of starting a new selection. Like WhatsApp Web, a new press
// always starts a new selection; double and triple clicks still work.
const selectionHit = event => {
  const selection = window.getSelection?.();
  if (!selection || selection.isCollapsed || !selection.rangeCount)
    return false;
  const range = selection.getRangeAt(0);
  return [...range.getClientRects()].some(
    rect =>
      event.clientX >= rect.left &&
      event.clientX <= rect.right &&
      event.clientY >= rect.top &&
      event.clientY <= rect.bottom
  );
};

const startFreshSelection = event => {
  if (event.button !== 0 || event.detail > 1 || event.shiftKey) return;
  if (event.target.closest?.('a, button, input, textarea, img, video, audio'))
    return;
  if (selectionHit(event)) window.getSelection().removeAllRanges();
};

const blockTextDrag = event => {
  // Selected text is never dragged out of a bubble; files and images keep
  // their own drag behaviour.
  const node = event.target;
  const el = node?.nodeType === 3 ? node.parentElement : node;
  if (!el?.closest?.('[draggable="true"], img, a, video'))
    event.preventDefault();
};
</script>

<template>
  <ul
    class="rotta-message-list bg-n-surface-1 px-2.5 sm:px-3"
    :class="{ 'rotta-message-list--email': isAnEmailChannel }"
    @mousedown="startFreshSelection"
    @dragstart="blockTextDrag"
  >
    <slot name="beforeAll" />
    <li
      v-for="(day, dayIndex) in dayGroups"
      :key="day.id"
      class="rotta-day-group"
    >
      <div
        class="rotta-day-pill-row"
        data-testid="message-day-separator"
        :style="{ zIndex: 4 + dayIndex }"
      >
        <span class="rotta-day-pill">{{ day.label }}</span>
      </div>
      <template v-for="{ message, index } in day.items" :key="message.id">
        <slot
          v-if="firstUnreadId && message.id === firstUnreadId"
          name="unreadBadge"
        />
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
    </li>
    <slot name="after" />
  </ul>
</template>

<style scoped>
/* Thread canvas comes from _rotta-macos-shell.scss (neutral slate-2); this
   file only shapes the bubbles. Colours are n-* tokens set in Base.vue. */
.rotta-message-list {
  min-width: 0;
  padding-top: 0.25rem;
  padding-bottom: 1rem;
  /* Lets wide bubbles (voice notes) size themselves to the chat column. */
  container-type: inline-size;
}

.rotta-day-group {
  flex-shrink: 0;
  list-style: none;
}

/* Day pill: centred, pinned to the top while its day scrolls by. Later days
   get a higher z-index (inline) and the pill is opaque, so when two pills
   meet at the top the newer one covers the older, as in WhatsApp. */
.rotta-day-pill-row {
  position: sticky;
  top: 0.5rem;
  z-index: 4;
  display: flex;
  justify-content: center;
  padding: 0.5rem 0 0.625rem;
  pointer-events: none;
}

.rotta-day-pill {
  padding: 0.25rem 0.75rem;
  color: rgb(var(--slate-11));
  font-size: 0.75rem;
  font-weight: 500;
  background: rgb(var(--solid-1));
  border-radius: 999px;
  box-shadow:
    0 0 0 0.5px var(--mac-hairline),
    0 1px 2px rgb(0 0 0 / 0.05);
  pointer-events: auto;
}

.rotta-message-list :deep(.rotta-message-bubble-container) {
  margin-bottom: 0.5rem;
}

.rotta-message-list :deep(.rotta-message-bubble-container.group-with-next) {
  margin-bottom: 2px;
}

/* The company's cards in a row are one list: a single box, thin lines. */
.rotta-message-list
  :deep(
    .rotta-message-bubble-container:is(
        :has(.tl-notes),
        :has(+ .rotta-message-bubble-container .tl-notes)
      )
  ) {
  margin-bottom: 0.5rem;
}

.rotta-message-list
  :deep(
    .rotta-message-bubble-container:has(.tl-notes):has(
        + .rotta-message-bubble-container .tl-notes
      )
  ) {
  margin-bottom: 1px;
}

.rotta-message-list
  :deep(
    .rotta-message-bubble-container:has(.tl-notes):has(
        + .rotta-message-bubble-container .tl-notes
      )
      .tl-note:last-child
  ) {
  border-end-start-radius: 0.25rem;
  border-end-end-radius: 0.25rem;
}

.rotta-message-list
  :deep(
    .rotta-message-bubble-container:has(.tl-notes)
      + .rotta-message-bubble-container
      .tl-note:first-child
  ) {
  border-start-start-radius: 0.25rem;
  border-start-end-radius: 0.25rem;
}

/* A reaction hangs below the bubble edge: keep room for it. */
.rotta-message-list
  :deep(.rotta-message-bubble-container:has(.rotta-reaction-pill)) {
  margin-bottom: 1.25rem;
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(:is(.rotta-bubble-incoming, .rotta-bubble-outgoing)) {
  color: rgb(var(--slate-12));
  line-height: 1.45;
}

/* Long words wrap; links read as links. */
.rotta-message-list :deep(.rotta-message-content) {
  overflow-wrap: anywhere;
}

.rotta-message-list :deep(.rotta-message-content a) {
  text-decoration: underline;
  text-decoration-thickness: from-font;
  text-underline-offset: 2px;
}

/* Shape, as in WhatsApp: 12px corners on every bubble, and a small tail on
   the first bubble of each run from the same sender (top corner on the
   sender's side). Bubbles outlined by a label colour skip the tail so the
   outline stays closed. */
.rotta-message-list:not(.rotta-message-list--email)
  :deep(:is(.left-bubble, .right-bubble)) {
  position: relative;
  border-radius: 12px;
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(
    .message-bubble-container:not(.group-with-next + .message-bubble-container)
      .rotta-message-bubble-shell:not(.rotta-message-bubble-shell--label-border)
      > .left-bubble
  ) {
  border-start-start-radius: 0;
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(
    .message-bubble-container:not(.group-with-next + .message-bubble-container)
      .rotta-message-bubble-shell:not(.rotta-message-bubble-shell--label-border)
      > .right-bubble
  ) {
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
  inset-inline-start: -8px;
  clip-path: polygon(0 0, 100% 0, 100% 100%);
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(
    .message-bubble-container:not(.group-with-next + .message-bubble-container)
      .rotta-message-bubble-shell:not(.rotta-message-bubble-shell--label-border)
      > .right-bubble::before
  ) {
  inset-inline-end: -8px;
  clip-path: polygon(0 0, 100% 0, 0 100%);
}

/* Incoming bubbles are white on the grey canvas: a hairline keeps the
   edge; ours are tinted and need only a whisper of depth. */
.rotta-message-list:not(.rotta-message-list--email)
  :deep(
    .rotta-message-bubble-shell:not(.rotta-message-bubble-shell--label-border)
      > :is(.left-bubble, .right-bubble)
  ) {
  box-shadow: 0 1px 1px rgb(0 0 0 / 0.05);
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep(
    .rotta-message-bubble-shell:not(.rotta-message-bubble-shell--label-border)
      > .rotta-bubble-incoming
  ) {
  box-shadow:
    0 0 0 0.5px var(--mac-hairline),
    0 1px 1px rgb(0 0 0 / 0.04);
}

/* Documents: the card fills the bubble with an even 4px frame and the time
   sits under it on the right, like WhatsApp. */
.rotta-message-list:not(.rotta-message-list--email)
  :deep([data-bubble-name='document'] > .rotta-message-meta) {
  margin-top: 0.1875rem;
  padding: 0 0.375rem 0.0625rem;
}

/* Voice notes: time and ticks on the duration line, bottom right, as on
   WhatsApp (only when nothing is shown under the player). */
.rotta-message-list
  :deep(
    [data-bubble-name='audio']:has(> .rotta-audio--compact)
      > .rotta-message-meta
  ) {
  margin-top: -1.375rem;
  position: relative;
  /* The row spans the whole bubble: only its time and ticks take clicks, so
     it never covers the Transcrever button under it. */
  pointer-events: none;
}

.rotta-message-list
  :deep(
    [data-bubble-name='audio']:has(> .rotta-audio--compact)
      > .rotta-message-meta
      > *
  ) {
  pointer-events: auto;
}

/* Photos and videos: the time sits on the picture, white on a soft fade. */
.rotta-message-list:not(.rotta-message-list--email)
  :deep([data-bubble-name='image'] > .rotta-message-meta) {
  position: absolute;
  right: 4px;
  bottom: 4px;
  z-index: 1;
  height: auto;
  margin: 0;
  padding: 1.25rem 0.5rem 0.3rem 2rem;
  color: #fff !important;
  background: radial-gradient(
    at bottom right,
    rgb(0 0 0 / 0.45),
    transparent 70%
  );
  border-bottom-right-radius: 10px;
  pointer-events: none;
}

.rotta-message-list:not(.rotta-message-list--email)
  :deep([data-bubble-name='image'] > .rotta-message-meta *) {
  color: #fff !important;
}

.rotta-message-list :deep(.message--unread) {
  scroll-margin-top: 1rem;
}

.rotta-message-list :deep(.rotta-message-bubble-container) {
  scroll-margin-top: 3rem;
}
</style>
