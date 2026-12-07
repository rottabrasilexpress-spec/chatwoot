<script setup>
import { nextTick, ref, watch, computed } from 'vue';
import { useTrack } from 'dashboard/composables';
import { COPILOT_EVENTS } from 'dashboard/helper/AnalyticsHelper/events';
import { useUISettings } from 'dashboard/composables/useUISettings';

import CopilotInput from './CopilotInput.vue';
import CopilotLoader from './CopilotLoader.vue';
import CopilotAgentMessage from './CopilotAgentMessage.vue';
import CopilotAssistantMessage from './CopilotAssistantMessage.vue';
import CopilotThinkingGroup from './CopilotThinkingGroup.vue';
import ToggleCopilotAssistant from './ToggleCopilotAssistant.vue';
import CopilotEmptyState from './CopilotEmptyState.vue';
import SidebarActionsHeader from 'dashboard/components-next/SidebarActionsHeader.vue';
import { useI18n } from 'vue-i18n';

const props = defineProps({
  messages: {
    type: Array,
    default: () => [],
  },
  conversationInboxType: {
    type: String,
    required: true,
  },
  assistants: {
    type: Array,
    default: () => [],
  },
  activeAssistant: {
    type: Object,
    default: () => ({}),
  },
  canSuggestReply: {
    type: Boolean,
    default: true,
  },
  conversationAiMode: {
    type: Boolean,
    default: false,
  },
  responsePending: { type: Boolean, default: false },
  responseError: { type: String, default: '' },
  historyLoading: { type: Boolean, default: false },
  historyError: { type: Boolean, default: false },
  hasOlderHistory: { type: Boolean, default: false },
  conversationId: { type: [Number, String], default: null },
});

const emit = defineEmits([
  'sendMessage',
  'reset',
  'setAssistant',
  'refreshResponse',
  'loadOlderHistory',
  'retryHistory',
]);

const { t } = useI18n();
const deepMode = ref(false);
const shortcuts = [
  { mode: 'pending', icon: 'i-lucide-list-checks' },
  { mode: 'prequote', icon: 'i-lucide-clipboard-list' },
  { mode: 'pricing', icon: 'i-lucide-calculator' },
];
const shortcutsDisabled = computed(
  () => props.responsePending || props.historyLoading || props.historyError
);

// The automatic review is open when a conversation opens and folds away as
// soon as the agent asks something, so the answer has the room.
const briefOpen = ref(true);

const sendMessage = message => {
  briefOpen.value = false;
  emit(
    'sendMessage',
    props.conversationAiMode && deepMode.value
      ? { message, mode: 'deep' }
      : message
  );
  useTrack(COPILOT_EVENTS.SEND_MESSAGE);
};

const useShortcut = mode => {
  briefOpen.value = false;
  const key = `CONVERSATION.COPILOT.SHORTCUTS.${mode.toUpperCase()}`;
  emit('sendMessage', { message: t(`${key}.PROMPT`), mode });
  useTrack(COPILOT_EVENTS.SEND_MESSAGE);
};

watch(
  () => props.conversationId,
  () => {
    deepMode.value = false;
    briefOpen.value = true;
  }
);
const chatContainer = ref(null);

const scrollToBottom = async () => {
  await nextTick();
  if (chatContainer.value) {
    chatContainer.value.scrollTop = chatContainer.value.scrollHeight;
  }
};

const groupedMessages = computed(() => {
  const result = [];
  let thinkingGroup = [];
  props.messages.forEach(message => {
    if (message.message_type === 'assistant_thinking') {
      thinkingGroup.push(message);
    } else {
      if (thinkingGroup.length > 0) {
        result.push({
          id: thinkingGroup[0].id,
          message_type: 'thinking_group',
          messages: thinkingGroup,
        });
        thinkingGroup = [];
      }
      result.push(message);
    }
  });
  if (thinkingGroup.length > 0) {
    result.push({
      id: thinkingGroup[0].id,
      message_type: 'thinking_group',
      messages: thinkingGroup,
    });
  }
  return result;
});

const isLastMessageFromAssistant = computed(() => {
  if (groupedMessages.value.length === 0) return false;

  return (
    groupedMessages.value[groupedMessages.value.length - 1].message_type ===
    'assistant'
  );
});

const { updateUISettings } = useUISettings();

const closeCopilotPanel = () => {
  updateUISettings({
    is_copilot_panel_open: false,
    is_contact_sidebar_open: false,
    is_conversation_ai_open: false,
  });
};

const handleSidebarAction = action => {
  if (action === 'reset') {
    emit('reset');
  }
};

const hasAssistants = computed(() => props.assistants.length > 0);
const canUseConversationAiInput = computed(
  () => hasAssistants.value || props.conversationAiMode
);
const hasMessages = computed(() => props.messages.length > 0);
const copilotButtons = computed(() => {
  if (hasMessages.value && !props.conversationAiMode) {
    return [
      {
        key: 'reset',
        icon: 'i-lucide-refresh-ccw',
        tooltip: t('CAPTAIN.COPILOT.RESET'),
      },
    ];
  }
  return [];
});
watch(() => props.messages.at(-1)?.id, scrollToBottom);

const showOlderHistory = async () => {
  if (!chatContainer.value) return;
  const height = chatContainer.value.scrollHeight;
  const top = chatContainer.value.scrollTop;
  emit('loadOlderHistory');
  const stop = watch(
    () => props.historyLoading,
    async loading => {
      if (loading) return;
      stop();
      await nextTick();
      if (chatContainer.value)
        chatContainer.value.scrollTop =
          top + chatContainer.value.scrollHeight - height;
    }
  );
};
</script>

<template>
  <div class="flex flex-col h-full text-sm leading-6 tracking-tight w-full">
    <SidebarActionsHeader
      :title="
        conversationAiMode
          ? $t('CONVERSATION.COPILOT.CONVERSATION_AI_TITLE')
          : $t('CAPTAIN.COPILOT.TITLE')
      "
      :buttons="copilotButtons"
      @click="handleSidebarAction"
      @close="closeCopilotPanel"
    />
    <div
      v-if="conversationAiMode && conversationId"
      class="rotta-ai-shortcuts"
      role="group"
      :aria-label="$t('CONVERSATION.COPILOT.CONVERSATION_AI_TITLE')"
    >
      <button
        v-for="shortcut in shortcuts"
        :key="shortcut.mode"
        type="button"
        :disabled="shortcutsDisabled"
        class="rotta-ai-shortcut"
        @click="useShortcut(shortcut.mode)"
      >
        <i :class="shortcut.icon" class="size-4" aria-hidden="true" />
        <span>{{
          t(
            `CONVERSATION.COPILOT.SHORTCUTS.${shortcut.mode.toUpperCase()}.LABEL`
          )
        }}</span>
      </button>
    </div>
    <section
      v-if="$slots['automatic-brief']"
      class="rotta-ai-brief"
      :class="{ 'rotta-ai-brief--open': briefOpen }"
    >
      <button
        type="button"
        class="rotta-ai-brief__toggle"
        :aria-expanded="briefOpen"
        aria-controls="rotta-ai-brief-body"
        @click="briefOpen = !briefOpen"
      >
        <span
          class="i-lucide-sparkles size-4 rotta-ai-brief__spark"
          aria-hidden="true"
        />
        <span class="rotta-ai-brief__title">
          {{ t('CONVERSATION.AUTOMATIC_BRIEF.TITLE') }}
        </span>
        <span class="rotta-ai-brief__hint">
          {{ briefOpen ? 'Recolher' : 'Ver análise' }}
        </span>
        <span
          class="i-lucide-chevron-down size-4 rotta-ai-brief__chevron"
          aria-hidden="true"
        />
      </button>
      <div
        v-show="briefOpen"
        id="rotta-ai-brief-body"
        role="region"
        :aria-label="t('CONVERSATION.AUTOMATIC_BRIEF.TITLE')"
        tabindex="0"
        class="rotta-ai-brief__body"
      >
        <slot name="automatic-brief" />
      </div>
    </section>
    <div
      ref="chatContainer"
      class="flex-1 min-h-0 flex px-4 py-4 overflow-y-auto items-start"
    >
      <div
        v-if="historyError"
        role="alert"
        class="flex flex-col items-start gap-2 text-n-slate-11"
      >
        {{ t('CONVERSATION.COPILOT.HISTORY_ERROR') }}
        <button
          type="button"
          class="text-n-blue-11 underline"
          @click="emit('retryHistory')"
        >
          {{ t('CONVERSATION.COPILOT.RETRY_HISTORY') }}
        </button>
      </div>
      <div
        v-else-if="hasMessages"
        class="space-y-6 flex-1 flex flex-col w-full min-w-0"
      >
        <button
          v-if="hasOlderHistory"
          type="button"
          class="self-center rounded-md border border-n-weak px-3 py-1.5 text-xs text-n-blue-11"
          :disabled="historyLoading"
          @click="showOlderHistory"
        >
          {{ t('CONVERSATION.COPILOT.OLDER_HISTORY') }}
        </button>
        <template v-for="(item, index) in groupedMessages" :key="item.id">
          <CopilotAgentMessage
            v-if="item.message_type === 'user'"
            :message="item.message"
          />
          <CopilotAssistantMessage
            v-else-if="item.message_type === 'assistant'"
            :message="item.message"
            :is-last-message="index === groupedMessages.length - 1"
            :conversation-inbox-type="conversationInboxType"
          />
          <CopilotThinkingGroup
            v-else
            :messages="item.messages"
            :default-collapsed="isLastMessageFromAssistant"
          />
        </template>

        <CopilotLoader
          v-if="
            conversationAiMode ? responsePending : !isLastMessageFromAssistant
          "
        />
        <div
          v-if="
            conversationAiMode && responseError && !isLastMessageFromAssistant
          "
          role="alert"
          class="rounded-lg border border-n-weak bg-n-alpha-2 p-3 text-n-slate-12"
        >
          <p>{{ responseError }}</p>
          <button
            type="button"
            data-conversation-ai-refresh
            class="mt-2 text-n-blue-11 underline"
            @click="emit('refreshResponse')"
          >
            {{ $t('CONVERSATION.COPILOT.CHECK_RESPONSE') }}
          </button>
        </div>
      </div>
      <CopilotLoader
        v-else-if="historyLoading || (conversationAiMode && responsePending)"
      />
      <p v-else-if="conversationAiMode" class="text-n-slate-11">
        {{ t('CONVERSATION.COPILOT.PERSONAL_EMPTY') }}
      </p>
      <CopilotEmptyState
        v-else
        :has-assistants="canUseConversationAiInput"
        :can-suggest-reply="canSuggestReply"
        @use-suggestion="sendMessage"
      />
    </div>

    <div class="rotta-ai-composer">
      <CopilotInput
        v-if="canUseConversationAiInput"
        :key="conversationAiMode ? conversationId : 'copilot'"
        class="w-full"
        :placeholder="
          conversationAiMode ? 'Pergunte sobre esta conversa…' : undefined
        "
        :disabled="conversationAiMode && (shortcutsDisabled || !conversationId)"
        :dictation-conversation-id="conversationAiMode ? conversationId : null"
        @send="sendMessage"
      />
      <div
        v-if="conversationAiMode || assistants.length > 1"
        class="rotta-ai-composer__bar"
      >
        <ToggleCopilotAssistant
          v-if="assistants.length > 1"
          :assistants="assistants"
          :active-assistant="activeAssistant"
          @set-assistant="$event => emit('setAssistant', $event)"
        />
        <button
          v-if="conversationAiMode"
          type="button"
          role="switch"
          :aria-checked="deepMode"
          :title="t('CONVERSATION.COPILOT.DEEP_HINT')"
          class="rotta-ai-deep"
          :class="{ 'rotta-ai-deep--on': deepMode }"
          @click="deepMode = !deepMode"
        >
          <span class="rotta-ai-deep__track" aria-hidden="true">
            <span class="rotta-ai-deep__thumb" />
          </span>
          {{ t('CONVERSATION.COPILOT.DEEP') }}
        </button>
        <span v-if="conversationAiMode" class="rotta-ai-composer__note">
          {{ $t('CONVERSATION.COPILOT.CONVERSATION_AI_DESCRIPTION') }}
        </span>
      </div>
    </div>
  </div>
</template>

<style scoped>
.rotta-ai-shortcuts {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  padding: 0.75rem 1rem;
  @apply border-b border-n-weak;
}

.rotta-ai-shortcut {
  display: inline-flex;
  align-items: center;
  gap: 0.4rem;
  height: 2.125rem;
  padding: 0 0.85rem;
  @apply text-n-slate-12 bg-n-solid-1 border border-n-weak;
  border-radius: 999px;
  font-size: 0.8125rem;
  font-weight: 500;
  cursor: pointer;
  transition:
    background-color 0.15s ease,
    border-color 0.15s ease,
    transform 0.1s ease;
}

.rotta-ai-shortcut i {
  color: #2781f6;
}

.rotta-ai-shortcut:hover:not(:disabled) {
  border-color: rgb(39 129 246 / 0.45);
  background: rgb(39 129 246 / 0.06);
}

.rotta-ai-shortcut:active:not(:disabled) {
  transform: scale(0.97);
}

.rotta-ai-shortcut:disabled {
  cursor: progress;
  opacity: 0.5;
}

.rotta-ai-brief {
  display: flex;
  flex-direction: column;
  flex-shrink: 0;
  min-height: 0;
  @apply border-b border-n-weak;
}

.rotta-ai-brief--open {
  max-height: 46%;
}

.rotta-ai-brief__toggle {
  display: flex;
  flex-shrink: 0;
  align-items: center;
  gap: 0.5rem;
  width: 100%;
  min-height: 2.75rem;
  padding: 0 1rem;
  border: 0;
  background: transparent;
  text-align: start;
  cursor: pointer;
}

.rotta-ai-brief__toggle:hover {
  @apply bg-n-alpha-1;
}

.rotta-ai-brief__toggle:focus-visible {
  outline: 2px solid #2781f6;
  outline-offset: -2px;
}

.rotta-ai-brief__spark {
  flex-shrink: 0;
  color: #7c5cf5;
}

.rotta-ai-brief__title {
  flex: 1;
  min-width: 0;
  overflow: hidden;
  @apply text-n-slate-12;
  font-size: 0.8125rem;
  font-weight: 600;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.rotta-ai-brief__hint {
  flex-shrink: 0;
  color: #2781f6;
  font-size: 0.75rem;
  font-weight: 500;
}

.rotta-ai-brief__chevron {
  flex-shrink: 0;
  @apply text-n-slate-10;
  transition: transform 0.2s ease;
}

.rotta-ai-brief--open .rotta-ai-brief__chevron {
  transform: rotate(180deg);
}

.rotta-ai-brief__body {
  min-height: 0;
  overflow-y: auto;
  overscroll-behavior: contain;
  padding: 0 1rem 0.875rem;
}

.rotta-ai-brief__body:focus-visible {
  outline: 2px solid #2781f6;
  outline-offset: -2px;
}

.rotta-ai-composer {
  display: flex;
  flex-direction: column;
  flex-shrink: 0;
  gap: 0.5rem;
  padding: 0.625rem 0.75rem 0.75rem;
  @apply border-t border-n-weak;
}

.rotta-ai-composer__bar {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  min-width: 0;
  padding: 0 0.25rem;
}

.rotta-ai-composer__note {
  flex: 1;
  min-width: 0;
  overflow: hidden;
  @apply text-n-slate-10;
  font-size: 0.6875rem;
  text-align: end;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.rotta-ai-deep {
  display: inline-flex;
  flex-shrink: 0;
  align-items: center;
  gap: 0.45rem;
  padding: 0.125rem 0;
  @apply text-n-slate-11;
  background: transparent;
  border: 0;
  font-size: 0.75rem;
  font-weight: 500;
  cursor: pointer;
}

.rotta-ai-deep__track {
  position: relative;
  display: inline-block;
  width: 1.75rem;
  height: 1rem;
  border-radius: 999px;
  @apply bg-n-alpha-3;
  transition: background-color 0.2s ease;
}

.rotta-ai-deep__thumb {
  position: absolute;
  top: 0.125rem;
  left: 0.125rem;
  width: 0.75rem;
  height: 0.75rem;
  border-radius: 999px;
  background: #fff;
  box-shadow: 0 1px 2px rgb(15 23 42 / 0.25);
  transition: transform 0.2s ease;
}

.rotta-ai-deep--on {
  @apply text-n-slate-12;
}

.rotta-ai-deep--on .rotta-ai-deep__track {
  background: #34c759;
}

.rotta-ai-deep--on .rotta-ai-deep__thumb {
  transform: translateX(0.75rem);
}

.rotta-ai-deep:focus-visible {
  outline: 2px solid #2781f6;
  outline-offset: 2px;
  border-radius: 6px;
}

@media (prefers-reduced-motion: reduce) {
  .rotta-ai-shortcut,
  .rotta-ai-brief__chevron,
  .rotta-ai-deep__track,
  .rotta-ai-deep__thumb {
    transition: none;
  }
}
</style>
