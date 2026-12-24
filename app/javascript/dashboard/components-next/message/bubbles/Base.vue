<script setup>
import { computed, ref } from 'vue';

import MessageMeta from '../MessageMeta.vue';
import CaptainGenerationDetails from '../CaptainGenerationDetails.vue';

import { emitter } from 'shared/helpers/mitt';
import { useMessageContext } from '../provider.js';
import { useI18n } from 'vue-i18n';
import { useStore } from 'vuex';
import { useAlert } from 'dashboard/composables';
import { parseAPIErrorResponse } from 'dashboard/store/utils/api';
import { inlineFinanceSignature } from 'dashboard/helper/rottaFinanceSignature';
import { getMessageDisplayContent } from '../helpers/messageContent';

import MessageFormatter from 'shared/helpers/MessageFormatter.js';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import {
  MESSAGE_STATUS,
  MESSAGE_TYPES,
  MESSAGE_VARIANTS,
  ORIENTATION,
  SENDER_TYPES,
} from '../constants';

const props = defineProps({
  hideMeta: { type: Boolean, default: false },
  // WhatsApp: the time sits on the last text line when there is room.
  inlineMeta: { type: Boolean, default: false },
  // Emoji-only messages are drawn large, without a bubble.
  bare: { type: Boolean, default: false },
});

const {
  variant,
  orientation,
  inReplyTo,
  id,
  sender,
  senderType,
  contentAttributes,
  conversationId,
  sourceId,
  status,
  messageType,
  isPrivate,
  starred,
} = useMessageContext();
const { t } = useI18n();
const store = useStore();

const isCaptainMessage = computed(
  () =>
    (sender.value?.type ?? senderType.value) === SENDER_TYPES.CAPTAIN_ASSISTANT
);

const metaColorClass = computed(() =>
  variant.value === MESSAGE_VARIANTS.PRIVATE
    ? 'text-n-amber-12/60'
    : 'text-n-slate-10'
);

const emailMetaClass = computed(() =>
  variant.value === MESSAGE_VARIANTS.EMAIL ? 'px-3 pb-3' : ''
);

// Muted macOS palette: incoming = surface, ours = soft accent tint,
// private notes keep their amber tint.
const varaintBaseMap = {
  [MESSAGE_VARIANTS.AGENT]: 'bg-[var(--bubble-out)] text-n-slate-12',
  [MESSAGE_VARIANTS.PRIVATE]:
    'bg-n-solid-amber text-n-amber-12 [&_.prosemirror-mention-node]:font-semibold',
  [MESSAGE_VARIANTS.USER]: 'bg-[var(--bubble-in)] text-n-slate-12',
  [MESSAGE_VARIANTS.ACTIVITY]: 'bg-n-alpha-1 text-n-slate-11 text-sm',
  [MESSAGE_VARIANTS.BOT]: 'bg-[var(--bubble-out)] text-n-slate-12',
  [MESSAGE_VARIANTS.TEMPLATE]: 'bg-[var(--bubble-out)] text-n-slate-12',
  [MESSAGE_VARIANTS.ERROR]: 'bg-n-solid-red text-n-slate-12',
  [MESSAGE_VARIANTS.EMAIL]: 'w-full',
  [MESSAGE_VARIANTS.UNSUPPORTED]:
    'bg-n-solid-amber/70 border border-dashed border-n-amber-12 text-n-amber-12',
};

const orientationMap = {
  [ORIENTATION.LEFT]: 'left-bubble relative rounded-xl',
  [ORIENTATION.RIGHT]: 'right-bubble relative rounded-xl',
  [ORIENTATION.CENTER]: 'rounded-md',
};

const messageClass = computed(() => {
  if (props.bare) {
    return [
      'rotta-bubble--bare text-n-slate-12',
      orientation.value === ORIENTATION.RIGHT ? 'right-bare' : 'left-bare',
    ];
  }

  const classToApply = [varaintBaseMap[variant.value]];

  if (variant.value === MESSAGE_VARIANTS.USER) {
    classToApply.push('rotta-bubble-incoming');
  } else if (
    [
      MESSAGE_VARIANTS.AGENT,
      MESSAGE_VARIANTS.BOT,
      MESSAGE_VARIANTS.TEMPLATE,
    ].includes(variant.value)
  ) {
    classToApply.push('rotta-bubble-outgoing');
  } else if (variant.value === MESSAGE_VARIANTS.PRIVATE) {
    classToApply.push('rotta-bubble-private');
  } else if (variant.value === MESSAGE_VARIANTS.ERROR) {
    classToApply.push('rotta-bubble-failed');
  }

  if (variant.value !== MESSAGE_VARIANTS.ACTIVITY) {
    classToApply.push(orientationMap[orientation.value]);
  } else {
    classToApply.push('rounded-lg');
  }

  return classToApply;
});

const scrollToMessage = () => {
  if (!inReplyTo.value?.id) return;
  emitter.emit(BUS_EVENTS.SCROLL_TO_MESSAGE, {
    messageId: inReplyTo.value.id,
  });
};

// WhatsApp shows the time on every bubble, grouped or not.
const shouldShowMeta = computed(
  () => !props.hideMeta && variant.value !== MESSAGE_VARIANTS.ACTIVITY
);

const isForwarded = computed(() => !!contentAttributes.value?.rottaForwarded);
const ownReaction = computed(
  () => contentAttributes.value?.rottaReaction || ''
);
// Reactions folded in from "[ reação ]" messages (see foldReactionMessages):
// the customer's, plus ours when it was sent from the phone.
const foldedReactions = computed(
  () => contentAttributes.value?.rottaFoldedReactions || {}
);
const customerReaction = computed(() => foldedReactions.value.customer || '');
const reaction = computed(() =>
  [ownReaction.value || foldedReactions.value.us || '', customerReaction.value]
    .filter(Boolean)
    .join(' ')
);

// The inline time only works when the text is the last thing in the bubble.
const useInlineMeta = computed(
  () =>
    props.inlineMeta &&
    shouldShowMeta.value &&
    !isCaptainMessage.value &&
    variant.value !== MESSAGE_VARIANTS.EMAIL
);

const hasTicks = computed(
  () =>
    !isPrivate?.value &&
    [MESSAGE_TYPES.OUTGOING, MESSAGE_TYPES.TEMPLATE].includes(
      messageType?.value
    )
);

// Room reserved on the last text line for the time (and ticks, lock, marks).
const metaSpace = computed(() => {
  let px = 40;
  if (hasTicks.value) px += 20;
  if (isPrivate?.value) px += 16;
  if (contentAttributes.value?.edited) px += 50;
  if (contentAttributes.value?.rottaPinned) px += 16;
  if (starred?.value) px += 16;
  return `${px}px`;
});

const replyToPreview = computed(() => {
  if (!inReplyTo.value) return '';

  const { attachments } = inReplyTo.value;
  const content = getMessageDisplayContent(
    inReplyTo.value.content || '',
    attachments
  );

  if (content)
    return new MessageFormatter(inlineFinanceSignature(content))
      .formattedMessage;
  if (attachments?.length) {
    const firstAttachment = attachments[0];
    const fileType = firstAttachment.fileType ?? firstAttachment.file_type;

    return t(`CHAT_LIST.ATTACHMENTS.${fileType}.CONTENT`);
  }

  return t('CONVERSATION.REPLY_MESSAGE_NOT_FOUND');
});

// A small picture on the right of the quote, as on WhatsApp.
const replyThumb = computed(() => {
  const first = inReplyTo.value?.attachments?.[0];
  if (!first) return '';
  const fileType = first.fileType ?? first.file_type;
  if (fileType !== 'image') return '';
  return first.thumbUrl || first.thumb_url || first.dataUrl || first.data_url;
});

// Quoted messages we sent often have no sender (API or phone echoes).
const isOutgoingReply = message =>
  [1, 'outgoing'].includes(message?.message_type ?? message?.messageType);

const replyToSenderName = computed(() => {
  const replyMessage = inReplyTo.value;
  const replySender = replyMessage?.sender || {};

  return (
    replySender.name ||
    replyMessage?.sender_name ||
    replyMessage?.senderName ||
    (isOutgoingReply(replyMessage)
      ? t('CONVERSATION.LAST_REPLY_FROM_TEAM')
      : t('CONVERSATION.CONTACT'))
  );
});

// Our own reaction (the only one the backend stores) can be removed by
// clicking it, when the provider can still update it.
const canRemoveReaction = computed(
  () =>
    !!ownReaction.value &&
    !!sourceId?.value &&
    ![MESSAGE_STATUS.FAILED, MESSAGE_STATUS.PROGRESS].includes(status?.value)
);
const reactionTitle = computed(() => {
  if (canRemoveReaction.value) return t('ROTTA_MESSAGE.REACTION_REMOVE');
  if (customerReaction.value) return t('ROTTA_MESSAGE.REACTION_FROM_CUSTOMER');
  return t('ROTTA_MESSAGE.REACTION_FROM_US');
});
const isRemovingReaction = ref(false);
const removeReaction = async () => {
  if (!canRemoveReaction.value || isRemovingReaction.value) return;
  isRemovingReaction.value = true;
  try {
    await store.dispatch('reactToMessage', {
      conversationId: conversationId.value,
      messageId: id.value,
      emoji: '',
    });
    useAlert(t('CONVERSATION.CONTEXT_MENU.REACTION_REMOVED'));
  } catch (error) {
    useAlert(parseAPIErrorResponse(error));
  } finally {
    isRemovingReaction.value = false;
  }
};
</script>

<template>
  <div
    class="text-sm min-w-0"
    :class="[
      messageClass,
      {
        'max-w-lg': variant !== MESSAGE_VARIANTS.EMAIL,
        'rotta-bubble--inline-meta': useInlineMeta,
        'rotta-bubble--has-reaction': reaction,
      },
    ]"
    :style="useInlineMeta ? { '--rotta-meta-space': metaSpace } : undefined"
  >
    <div v-if="isForwarded" class="rotta-message-forwarded">
      <span class="i-lucide-forward size-3.5" aria-hidden="true" />
      {{ t('CONVERSATION.CONTEXT_MENU.FORWARDED_LABEL') }}
    </div>
    <button
      v-if="inReplyTo"
      type="button"
      class="rotta-reply-preview"
      :title="t('ROTTA_MESSAGE.QUOTE_JUMP')"
      @click.stop="scrollToMessage"
    >
      <span class="rotta-reply-preview__text">
        <span class="rotta-reply-author">{{ replyToSenderName }}</span>
        <span
          v-dompurify-html="replyToPreview"
          class="prose prose-bubble rotta-reply-excerpt"
        />
      </span>
      <img
        v-if="replyThumb"
        :src="replyThumb"
        alt=""
        class="rotta-reply-thumb skip-context-menu"
        loading="lazy"
      />
    </button>
    <slot />
    <template v-if="shouldShowMeta">
      <CaptainGenerationDetails
        v-if="isCaptainMessage"
        :message-id="id"
        class="mt-2"
      >
        <template #meta>
          <MessageMeta :class="[emailMetaClass, metaColorClass]" />
        </template>
      </CaptainGenerationDetails>
      <MessageMeta
        v-else
        :class="[emailMetaClass, metaColorClass]"
        class="rotta-message-meta justify-end"
      />
    </template>
    <component
      :is="canRemoveReaction ? 'button' : 'span'"
      v-if="reaction"
      :type="canRemoveReaction ? 'button' : undefined"
      class="rotta-reaction-pill skip-context-menu"
      :class="{ 'is-removable': canRemoveReaction }"
      :title="reactionTitle"
      :aria-label="`${reactionTitle}: ${reaction}`"
      :disabled="canRemoveReaction ? isRemovingReaction : undefined"
      @click.stop="removeReaction"
    >
      {{ reaction }}
    </component>
  </div>
</template>

<style scoped>
/* Quoted message: a full-tint inset block (no one-sided bar), the author in
   the accent colour and a two-line excerpt. */
.rotta-reply-preview {
  display: flex;
  align-items: stretch;
  gap: 0.5rem;
  width: calc(100% + 0.5rem);
  min-width: 12rem;
  margin: -0.25rem -0.25rem 0.375rem;
  padding: 0.375rem 0.5rem;
  overflow: hidden;
  color: inherit;
  text-align: start;
  background: rgb(var(--slate-12) / 0.05);
  border: 0;
  border-radius: 8px;
  cursor: pointer;
  transition: background-color 150ms var(--mac-ease, ease);
}

.rotta-reply-preview:hover {
  background: rgb(var(--slate-12) / 0.08);
}

.rotta-reply-preview:focus-visible {
  outline: 2px solid var(--mac-focus);
  outline-offset: 1px;
}

.rotta-reply-preview__text {
  display: flex;
  flex: 1 1 auto;
  min-width: 0;
  flex-direction: column;
}

.rotta-reply-author {
  overflow: hidden;
  color: rgb(var(--blue-11));
  font-size: 0.75rem;
  font-weight: 600;
  line-height: 1.125rem;
  white-space: nowrap;
  text-overflow: ellipsis;
}

.rotta-reply-excerpt {
  display: -webkit-box;
  overflow: hidden;
  color: rgb(var(--slate-11));
  font-size: 0.8125rem;
  line-height: 1.125rem;
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
}

.rotta-reply-excerpt :deep(p) {
  margin: 0;
}

.rotta-reply-thumb {
  flex: 0 0 auto;
  width: 2.75rem;
  height: 2.75rem;
  margin: -0.125rem -0.25rem -0.125rem 0;
  object-fit: cover;
  border-radius: 6px;
}

.rotta-message-forwarded {
  @apply mb-1 flex items-center gap-1 text-xs italic text-n-slate-10;
}

/* Time on the last line (WhatsApp): the text reserves room for it, and the
   meta row is pulled up onto that line. */
.rotta-bubble--inline-meta :deep(.rotta-message-content > :last-child::after),
.rotta-bubble--inline-meta :deep(.rotta-message-content:not(:has(> *))::after) {
  display: inline-block;
  width: var(--rotta-meta-space, 3.5rem);
  height: 1px;
  content: '';
}

.rotta-bubble--inline-meta > .rotta-message-meta {
  position: relative;
  width: fit-content;
  margin-top: -16px;
  margin-inline-start: auto;
  height: 16px;
}

.rotta-message-meta {
  margin-top: 0.125rem;
  font-size: 11px;
  line-height: 16px;
}

/* Emoji-only: no bubble; the time sits in a small pill under it. */
.rotta-bubble--bare {
  display: flex;
  flex-direction: column;
  gap: 0.125rem;
  background: transparent;
}

.left-bare {
  align-items: flex-start;
}

.right-bare {
  align-items: flex-end;
}

.rotta-bubble--bare > .rotta-message-meta {
  height: 18px;
  margin: 0;
  padding: 0 0.4rem;
  background: rgb(var(--solid-1) / 0.9);
  border-radius: 999px;
  box-shadow: 0 0 0 0.5px var(--mac-hairline);
}

/* Reaction: a small pill overlapping the bubble's bottom edge. */
.rotta-reaction-pill {
  position: absolute;
  bottom: -15px;
  z-index: 2;
  display: inline-flex;
  min-width: 1.75rem;
  height: 1.375rem;
  align-items: center;
  justify-content: center;
  padding: 0 0.375rem;
  font-size: 0.875rem;
  line-height: 1;
  background: rgb(var(--solid-1));
  border: 0;
  border-radius: 999px;
  box-shadow:
    0 0 0 0.5px var(--mac-hairline),
    0 1px 3px rgb(0 0 0 / 0.08);
}

.left-bubble > .rotta-reaction-pill,
.left-bare > .rotta-reaction-pill {
  inset-inline-start: 0.5rem;
}

.right-bubble > .rotta-reaction-pill,
.right-bare > .rotta-reaction-pill {
  inset-inline-end: 0.5rem;
}

.rotta-reaction-pill.is-removable {
  cursor: pointer;
  transition: background-color 150ms var(--mac-ease, ease);
}

.rotta-reaction-pill.is-removable:hover {
  background: rgb(var(--slate-3));
}

.rotta-reaction-pill:focus-visible {
  outline: 2px solid var(--mac-focus);
  outline-offset: 1px;
}

.rotta-bubble--bare {
  position: relative;
}

@media (prefers-reduced-motion: reduce) {
  .rotta-reply-preview,
  .rotta-reaction-pill {
    transition: none;
  }
}
</style>
