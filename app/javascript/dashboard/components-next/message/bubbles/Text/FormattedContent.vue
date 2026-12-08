<script setup>
import { computed } from 'vue';
import { useMessageContext } from '../../provider.js';
import { useMapGetter } from 'dashboard/composables/store';
import { isRottaReplyMessage } from 'shared/mixins/inboxMixin';

import MessageFormatter from 'shared/helpers/MessageFormatter.js';
import { MESSAGE_VARIANTS } from '../../constants';

const props = defineProps({
  content: {
    type: String,
    required: true,
  },
});

const { variant, inboxId, isEmailInbox } = useMessageContext();
const inboxGetter = useMapGetter('inboxes/getInbox');

// Rotta sends customer messages to WhatsApp exactly as stored, so *bold* and
// ~strike~ use WhatsApp's single markers. Markdown would read *x* as italic.
const WHATSAPP_BOLD =
  /(^|[^\p{L}\p{N}*])\*(?=[^\s*])([^*\n]*?[^\s*])\*(?![\p{L}\p{N}*])/gmu;
const WHATSAPP_STRIKE =
  /(^|[^\p{L}\p{N}~])~(?=[^\s~])([^~\n]*?[^\s~])~(?![\p{L}\p{N}~])/gmu;

const isWhatsAppText = computed(() => {
  const nonCustomerVariants = [
    MESSAGE_VARIANTS.ACTIVITY,
    MESSAGE_VARIANTS.PRIVATE,
    MESSAGE_VARIANTS.EMAIL,
  ];
  if (nonCustomerVariants.includes(variant.value)) return false;

  return isRottaReplyMessage({
    channelType: inboxGetter.value?.(inboxId?.value)?.channel_type,
    inboxId: inboxId?.value,
    isEmailInbox: isEmailInbox?.value,
  });
});

const formattedContent = computed(() => {
  if (variant.value === MESSAGE_VARIANTS.ACTIVITY) {
    return props.content;
  }

  const content = isWhatsAppText.value
    ? props.content
        .replace(WHATSAPP_BOLD, '$1**$2**')
        .replace(WHATSAPP_STRIKE, '$1~~$2~~')
    : props.content;
  return new MessageFormatter(content).formattedMessage;
});
</script>

<template>
  <span
    v-dompurify-html="formattedContent"
    class="prose prose-bubble rotta-message-content"
    :class="{ 'rotta-whatsapp-text': isWhatsAppText }"
  />
</template>

<style scoped>
.rotta-message-content {
  display: block;
}

/* Keep formatted WhatsApp-style messages compact without changing typography
 * for articles, templates, or any other prose content in the application. */
.rotta-message-content :deep(p) {
  margin-block: 0.2rem;
  line-height: 1.3;
}

/* A blank line in a WhatsApp message shows as an empty line on the phone. */
.rotta-whatsapp-text :deep(p) {
  margin-block: 1.3em;
}

.rotta-message-content :deep(p:first-child) {
  margin-top: 0;
}

.rotta-message-content :deep(p:last-child) {
  margin-bottom: 0;
}

.rotta-message-content :deep(ul),
.rotta-message-content :deep(ol) {
  margin-block: 0.2rem;
  line-height: 1.3;
}

.rotta-message-content :deep(li) {
  margin-block: 0;
  line-height: 1.3;
}

.prose-bubble :deep(.prosemirror-mention-node) {
  display: inline-block;
  padding: 0 0.25rem;
  color: rgb(var(--blue-11));
  font-weight: 650;
  background: color-mix(in srgb, rgb(var(--blue-3)) 72%, transparent);
  border-radius: 0.35rem;
}

.dark .prose-bubble :deep(.prosemirror-mention-node) {
  color: rgb(var(--blue-12));
  background: color-mix(in srgb, rgb(var(--blue-9)) 28%, transparent);
}
</style>
