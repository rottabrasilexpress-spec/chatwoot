<script setup>
import { computed, onScopeDispose, ref, watch } from 'vue';
import BaseBubble from 'next/message/bubbles/Base.vue';
import FormattedContent from './FormattedContent.vue';
import LinkPreview from './LinkPreview.vue';
import FinanceSignature from './FinanceSignature.vue';
import { splitFinanceSignature } from 'dashboard/helper/rottaFinanceSignature';
import { firstLink } from 'dashboard/helper/linkPreview';
import AttachmentChips from 'next/message/chips/AttachmentChips.vue';
import TranslationToggle from 'dashboard/components-next/message/TranslationToggle.vue';
import {
  ATTACHMENT_TYPES,
  MESSAGE_TYPES,
  MESSAGE_VARIANTS,
} from '../../constants';
import { useMessageContext } from '../../provider.js';
import { useTranslations } from 'dashboard/composables/useTranslations';
import {
  getMessageDisplayContent,
  isMediaArriving,
} from '../../helpers/messageContent';
import { emojiOnlyCount } from '../../helpers/rottaMessageUi';
import { useI18n } from 'vue-i18n';

const {
  content,
  attachments,
  contentAttributes,
  messageType,
  variant,
  inReplyTo,
  createdAt,
} = useMessageContext();
const { t } = useI18n();

const { hasTranslations, translationContent } =
  useTranslations(contentAttributes);

const renderOriginal = ref(false);

const isDeletedMessage = computed(() => contentAttributes.value?.deleted);
const deletedMessageLabel = computed(() => {
  const deletedBy =
    contentAttributes.value?.deletedBy || contentAttributes.value?.deleted_by;
  return deletedBy === 'customer'
    ? t('CONVERSATION.DELETED_MESSAGE_BY_CUSTOMER')
    : t('CONVERSATION.DELETED_MESSAGE');
});

const renderContent = computed(() => {
  if (isDeletedMessage.value) return deletedMessageLabel.value;

  if (renderOriginal.value) {
    return content.value;
  }

  if (hasTranslations.value) {
    return translationContent.value;
  }

  return content.value;
});

const fullContent = computed(() =>
  getMessageDisplayContent(renderContent.value, attachments.value)
);

// A client may paste the calculator's text back: only ours gets the header.
const financeMessage = computed(() =>
  !isDeletedMessage.value && messageType.value === MESSAGE_TYPES.OUTGOING
    ? splitFinanceSignature(fullContent.value)
    : { signed: false, body: fullContent.value }
);
const displayedContent = computed(() => financeMessage.value.body);

const isTemplate = computed(() => {
  return messageType.value === MESSAGE_TYPES.TEMPLATE;
});

const allAttachments = computed(() =>
  Array.isArray(attachments.value) ? attachments.value : []
);
const MEDIA_TYPES = [ATTACHMENT_TYPES.IMAGE, ATTACHMENT_TYPES.VIDEO];
const hasMedia = computed(() =>
  allAttachments.value.some(item => MEDIA_TYPES.includes(item.fileType))
);
const hasOtherAttachments = computed(() =>
  allAttachments.value.some(item => !MEDIA_TYPES.includes(item.fileType))
);

// "Áudio" alone looked like a message that failed: it says the file is coming.
const now = ref(Date.now());
const isArriving = computed(
  () =>
    !isDeletedMessage.value &&
    isMediaArriving(
      content.value,
      attachments.value,
      createdAt?.value,
      now.value
    )
);
let waiting = null;
watch(
  isArriving,
  on => {
    clearInterval(waiting);
    if (on)
      waiting = setInterval(() => {
        now.value = Date.now();
      }, 15000);
  },
  { immediate: true }
);
onScopeDispose(() => clearInterval(waiting));

const isEmpty = computed(() => {
  return !displayedContent.value && !allAttachments.value.length;
});

// WhatsApp draws a message of 1–3 emoji large and without a bubble.
const emojiCount = computed(() => {
  if (isDeletedMessage.value || hasTranslations.value || inReplyTo?.value)
    return 0;
  if (allAttachments.value.length) return 0;
  const bubbleVariants = [
    MESSAGE_VARIANTS.USER,
    MESSAGE_VARIANTS.AGENT,
    MESSAGE_VARIANTS.BOT,
  ];
  if (!bubbleVariants.includes(variant?.value)) return 0;
  return emojiOnlyCount(displayedContent.value);
});

// The links under a WhatsApp message with buttons, such as the notice to Caio.
const buttons = computed(() => {
  const { rottaButtons, rotta_buttons: raw } = contentAttributes.value || {};
  const list = isDeletedMessage.value ? [] : rottaButtons || raw || [];
  return list.filter(button => /^https?:\/\//i.test(button?.url || ''));
});

const isTemplateWithEmail = computed(
  () => isTemplate.value && !!contentAttributes.value?.submittedEmail
);

// Photos and videos only, no text: the time sits on the picture.
const isMediaOnly = computed(
  () =>
    hasMedia.value &&
    !hasOtherAttachments.value &&
    !displayedContent.value &&
    !isTemplateWithEmail.value
);

// A photo or video with a caption: the text is as wide as the picture.
const isMediaCaption = computed(
  () => hasMedia.value && !isMediaOnly.value && !hasOtherAttachments.value
);

// The time can share the last line only when the text ends the bubble.
const inlineMeta = computed(
  () =>
    !!displayedContent.value &&
    !hasTranslations.value &&
    !hasOtherAttachments.value &&
    !buttons.value.length &&
    !isTemplateWithEmail.value
);

// WhatsApp previews the first link of a text message.
const previewLink = computed(() => {
  if (isDeletedMessage.value || hasMedia.value || isTemplate.value) return '';
  if (buttons.value.length) return '';
  return firstLink(displayedContent.value);
});

const bubbleName = computed(() => (isMediaOnly.value ? 'image' : 'text'));

const handleSeeOriginal = () => {
  renderOriginal.value = !renderOriginal.value;
};
</script>

<template>
  <BaseBubble
    v-if="emojiCount"
    bare
    data-bubble-name="emoji"
    :aria-label="t('ROTTA_MESSAGE.EMOJI_ONLY_LABEL')"
  >
    <span class="rotta-emoji-only" :class="`rotta-emoji-only--${emojiCount}`">{{
      displayedContent.trim()
    }}</span>
  </BaseBubble>
  <BaseBubble
    v-else
    :class="[
      isMediaOnly ? 'overflow-hidden p-1' : 'px-2.5 pb-1.5 pt-1.5',
      { 'rotta-bubble--media': hasMedia, 'rotta-bubble--link': previewLink },
    ]"
    :inline-meta="inlineMeta"
    :data-bubble-name="bubbleName"
  >
    <div
      class="flex flex-col gap-1.5"
      :class="{ 'rotta-media-caption': isMediaCaption }"
    >
      <AttachmentChips
        v-if="hasMedia"
        only="media"
        :attachments="allAttachments"
        :class="isMediaOnly ? '' : 'rotta-media-in-text'"
      />
      <FinanceSignature v-if="financeMessage.signed" />
      <LinkPreview v-if="previewLink" :link="previewLink" />
      <span
        v-if="isEmpty"
        class="text-n-slate-11"
        :class="{ 'rotta-deleted-message': isDeletedMessage }"
      >
        {{ $t('CONVERSATION.NO_CONTENT') }}
      </span>
      <div
        v-if="displayedContent"
        class="flex items-start gap-1.5"
        :class="{ 'rotta-deleted-message': isDeletedMessage }"
      >
        <span
          v-if="isDeletedMessage"
          class="i-lucide-ban mt-[3px] size-3.5 shrink-0"
          aria-hidden="true"
        />
        <FormattedContent :content="displayedContent" class="min-w-0" />
        <span
          v-if="isArriving"
          class="rotta-arriving"
          role="status"
          :aria-label="t('ROTTA_MESSAGE.MEDIA_ARRIVING')"
          :title="t('ROTTA_MESSAGE.MEDIA_ARRIVING')"
        />
      </div>
      <TranslationToggle
        v-if="hasTranslations"
        class="-mt-1.5"
        :showing-original="renderOriginal"
        @toggle="handleSeeOriginal"
      />
      <AttachmentChips
        v-if="hasOtherAttachments"
        only="other"
        :attachments="allAttachments"
        class="gap-2"
      />
      <div v-if="buttons.length" class="rotta-bubble-buttons">
        <a
          v-for="button in buttons"
          :key="button.url"
          :href="button.url"
          target="_blank"
          rel="noopener noreferrer"
        >
          <span class="truncate">{{ button.title || button.url }}</span>
          <span
            class="i-lucide-arrow-up-right size-3.5 shrink-0"
            aria-hidden="true"
          />
        </a>
      </div>
      <template v-if="isTemplate">
        <div
          v-if="contentAttributes.submittedEmail"
          class="px-2 py-1 rounded-lg bg-n-alpha-3"
        >
          {{ contentAttributes.submittedEmail }}
        </div>
      </template>
    </div>
  </BaseBubble>
</template>

<style scoped>
p:last-child {
  margin-bottom: 0;
}

/* WhatsApp: deleted messages read as a quiet italic grey note. */
.rotta-deleted-message {
  color: rgb(var(--slate-10)) !important;
  font-style: italic;
}

.rotta-deleted-message :deep(*) {
  color: inherit !important;
}

/* The file is still on its way from WhatsApp. */
.rotta-arriving {
  flex-shrink: 0;
  align-self: center;
  width: 0.875rem;
  height: 0.875rem;
  border: 2px solid rgb(var(--slate-12) / 0.18);
  border-top-color: rgb(var(--slate-11));
  border-radius: 999px;
  animation: rotta-arriving 800ms linear infinite;
}

@keyframes rotta-arriving {
  to {
    transform: rotate(1turn);
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-arriving {
    animation-duration: 3s;
  }
}

/* WhatsApp: a photo's bubble is as wide as the photo; the caption wraps. */
.rotta-bubble--media {
  max-width: calc(330px + 0.5rem);
}

/* The picture sets the width: no empty strip beside a tall one. */
.rotta-media-caption {
  width: min-content;
  max-width: 100%;
  overflow-wrap: anywhere;
}

/* WhatsApp: a link preview sets the bubble's width; the text wraps under it. */
.rotta-bubble--link {
  max-width: calc(340px + 1.25rem);
}

/* Media sits flush with a 4px frame above the caption. */
.rotta-media-in-text {
  margin: -0.125rem -0.375rem 0.125rem;
}

/* WhatsApp: the buttons are rows of the bubble, under a hairline. */
.rotta-bubble-buttons {
  display: flex;
  flex-direction: column;
  margin: 0.125rem -0.625rem 0;
}

.rotta-bubble-buttons a {
  display: flex;
  align-items: center;
  justify-content: center;
  gap: 0.375rem;
  min-width: 0;
  min-height: 2.25rem;
  padding: 0 0.75rem;
  color: rgb(var(--blue-11));
  font-size: 0.875rem;
  font-weight: 500;
  text-decoration: none;
  border-top: 1px solid rgb(var(--slate-12) / 0.1);
}

.rotta-bubble-buttons a:hover {
  background: rgb(var(--slate-12) / 0.05);
}

.rotta-bubble-buttons a:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: -2px;
}

@media (pointer: coarse) {
  .rotta-bubble-buttons a {
    min-height: 2.75rem;
  }
}

.rotta-emoji-only {
  display: block;
  line-height: 1.15;
  letter-spacing: 0.04em;
}

.rotta-emoji-only--1 {
  font-size: 3rem;
}

.rotta-emoji-only--2 {
  font-size: 2.5rem;
}

.rotta-emoji-only--3 {
  font-size: 2.125rem;
}
</style>
