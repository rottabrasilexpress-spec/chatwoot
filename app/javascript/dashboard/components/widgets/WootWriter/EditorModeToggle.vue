<script setup>
import { computed } from 'vue';
import Icon from 'next/icon/Icon.vue';
import { REPLY_EDITOR_MODES } from './constants';

const props = defineProps({
  mode: {
    type: String,
    default: REPLY_EDITOR_MODES.REPLY,
  },
  disabled: {
    type: Boolean,
    default: false,
  },
  isReplyRestricted: {
    type: Boolean,
    default: false,
  },
  showConversationAi: {
    type: Boolean,
    default: false,
  },
  conversationAiActive: {
    type: Boolean,
    default: false,
  },
});

const emit = defineEmits(['setReplyMode', 'openConversationAi']);

/**
 * Private note is forced when replies are restricted; otherwise the mode
 * prop decides.
 */
const isPrivate = computed(
  () => props.isReplyRestricted || props.mode === REPLY_EDITOR_MODES.NOTE
);

const isLocked = computed(() => props.disabled || props.isReplyRestricted);
const replyActive = computed(
  () => !isPrivate.value && !props.conversationAiActive
);
const privateActive = computed(
  () => isPrivate.value && !props.conversationAiActive
);

const selectMode = mode => {
  emit('setReplyMode', mode);
};
</script>

<template>
  <div
    role="group"
    :aria-disabled="isLocked"
    class="rotta-mode-tabs"
    :class="{ 'cursor-not-allowed': isLocked }"
  >
    <button
      type="button"
      data-reply-mode
      class="rotta-mode-tab rotta-mode-tab--reply"
      :disabled="isLocked"
      :data-active="replyActive"
      :aria-pressed="replyActive"
      @click.stop="selectMode(REPLY_EDITOR_MODES.REPLY)"
    >
      <Icon icon="i-lucide-reply" class="rotta-mode-tab__icon" />
      {{ $t('CONVERSATION.REPLYBOX.REPLY') }}
    </button>
    <button
      type="button"
      data-private-note-mode
      class="rotta-mode-tab rotta-mode-tab--note"
      :disabled="isLocked"
      :data-active="privateActive"
      :aria-pressed="privateActive"
      @click.stop="selectMode(REPLY_EDITOR_MODES.NOTE)"
    >
      <Icon icon="i-lucide-lock-keyhole" class="rotta-mode-tab__icon" />
      {{ $t('CONVERSATION.REPLYBOX.PRIVATE_NOTE') }}
    </button>
    <button
      v-if="showConversationAi"
      type="button"
      data-conversation-ai-toggle
      class="rotta-mode-tab rotta-mode-tab--ai"
      :disabled="isLocked"
      :data-active="conversationAiActive"
      :aria-pressed="conversationAiActive"
      :title="$t('CONVERSATION.REPLYBOX.CONVERSATION_AI_HELPER')"
      @click.stop="$emit('openConversationAi')"
    >
      <Icon icon="i-lucide-sparkles" class="rotta-mode-tab__icon" />
      {{ $t('CONVERSATION.REPLYBOX.CONVERSATION_AI') }}
    </button>
  </div>
</template>

<style scoped>
/* Composer modes as quiet tabs that belong to the reply box: plain text at
   rest, a soft tinted pill in the mode's own colour when active (blue reply,
   amber private note like the note itself, violet AI). One highlight only,
   no sliding chip to drift out of place. */
.rotta-mode-tabs {
  display: flex;
  align-items: center;
  gap: 0.25rem;
  min-width: 0;
  /* On a phone the three tabs are wider than the row: scroll them sideways
     instead of running under the buttons on the right. */
  overflow-x: auto;
  scrollbar-width: none;
}

.rotta-mode-tabs::-webkit-scrollbar {
  display: none;
}

@media (max-width: 480px) {
  .rotta-mode-tabs {
    gap: 2px;
  }
}

.rotta-mode-tab {
  display: inline-flex;
  flex: 0 0 auto;
  align-items: center;
  gap: 0.375rem;
  height: 2rem;
  padding: 0 0.75rem;
  color: rgb(var(--slate-11));
  font-size: 0.8125rem;
  font-weight: 500;
  white-space: nowrap;
  background: transparent;
  border: 0;
  border-radius: 999px;
  cursor: pointer;
  transition:
    background-color 140ms ease,
    color 140ms ease;
}

.rotta-mode-tab__icon {
  width: 0.875rem;
  height: 0.875rem;
  opacity: 0.8;
}

.rotta-mode-tab:hover:not(:disabled) {
  color: rgb(var(--slate-12));
  background: rgb(var(--alpha-2));
}

.rotta-mode-tab:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 1px;
}

.rotta-mode-tab:disabled {
  cursor: not-allowed;
  opacity: 0.55;
}

.rotta-mode-tab[data-active='true'] {
  font-weight: 600;
}

.rotta-mode-tab[data-active='true'] .rotta-mode-tab__icon {
  opacity: 1;
}

.rotta-mode-tab--reply[data-active='true'] {
  color: #1a6fdc;
  background: rgb(var(--brand) / 0.1);
}

.rotta-mode-tab--note[data-active='true'] {
  color: rgb(var(--amber-11));
  background: rgb(var(--amber-3));
}

.rotta-mode-tab--ai {
  color: rgb(var(--violet-10));
}

.rotta-mode-tab--ai[data-active='true'] {
  color: rgb(var(--violet-11));
  background: rgb(var(--violet-3));
}

@media (max-width: 480px) {
  /* Tight enough for the three tabs to fit whole on a 390px phone. */
  .rotta-mode-tab {
    padding: 0 0.35rem;
    font-size: 0.75rem;
  }

  .rotta-mode-tab__icon {
    display: none;
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-mode-tab {
    transition: none;
  }
}
</style>
