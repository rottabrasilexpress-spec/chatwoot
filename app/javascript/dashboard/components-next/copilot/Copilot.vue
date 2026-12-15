<script setup>
import { nextTick, ref, watch, computed, useSlots } from 'vue';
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
  // Changes when a new automatic review arrives for this conversation.
  briefVersion: { type: [Number, String], default: null },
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
const shortcutKey = (mode, part) =>
  `CONVERSATION.COPILOT.SHORTCUTS.${mode.toUpperCase()}.${part}`;
const shortcutsDisabled = computed(
  () => props.responsePending || props.historyLoading || props.historyError
);

// Two views, each with the whole height and one scroll: the automatic review
// of the conversation and the agent's own questions. Asking something moves
// to the questions; a new review while there lights a dot on its tab.
const slots = useSlots();
const tab = ref('analysis');
const briefUnseen = ref(false);
const hasBrief = () =>
  Boolean(props.conversationAiMode && slots['automatic-brief']);
const showsAnalysis = () => hasBrief() && tab.value === 'analysis';

const chatContainer = ref(null);
const scrollToBottom = async () => {
  await nextTick();
  if (chatContainer.value) {
    chatContainer.value.scrollTop = chatContainer.value.scrollHeight;
  }
};

const openTab = name => {
  tab.value = name;
  if (name === 'analysis') briefUnseen.value = false;
  else scrollToBottom();
};

const onTabKeydown = event => {
  if (!['ArrowLeft', 'ArrowRight'].includes(event.key)) return;
  event.preventDefault();
  const next = tab.value === 'analysis' ? 'questions' : 'analysis';
  openTab(next);
  nextTick(() => document.getElementById(`rotta-ai-tab-${next}`)?.focus());
};

const sendMessage = message => {
  openTab('questions');
  emit(
    'sendMessage',
    props.conversationAiMode && deepMode.value
      ? { message, mode: 'deep' }
      : message
  );
  useTrack(COPILOT_EVENTS.SEND_MESSAGE);
};

const useShortcut = mode => {
  if (shortcutsDisabled.value) return;
  openTab('questions');
  emit('sendMessage', { message: t(shortcutKey(mode, 'PROMPT')), mode });
  useTrack(COPILOT_EVENTS.SEND_MESSAGE);
};

watch(
  () => props.briefVersion,
  (version, previous) => {
    if (version && previous && version !== previous && tab.value !== 'analysis')
      briefUnseen.value = true;
  }
);

watch(
  () => props.conversationId,
  () => {
    deepMode.value = false;
    briefUnseen.value = false;
    tab.value = 'analysis';
  }
);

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
  <div class="rotta-ai flex flex-col h-full text-sm leading-6 w-full">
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
      v-if="hasBrief()"
      class="rotta-ai-tabs"
      role="tablist"
      :aria-label="$t('CONVERSATION.COPILOT.CONVERSATION_AI_TITLE')"
    >
      <button
        id="rotta-ai-tab-analysis"
        type="button"
        role="tab"
        class="rotta-ai-tab"
        aria-controls="rotta-ai-analysis"
        :aria-selected="showsAnalysis()"
        :tabindex="showsAnalysis() ? 0 : -1"
        @click="openTab('analysis')"
        @keydown="onTabKeydown"
      >
        {{ t('CONVERSATION.COPILOT.TABS.ANALYSIS') }}
        <span
          v-if="briefUnseen"
          class="rotta-ai-tab__dot"
          :title="t('CONVERSATION.COPILOT.TABS.NEW_ANALYSIS')"
        />
      </button>
      <button
        id="rotta-ai-tab-questions"
        type="button"
        role="tab"
        class="rotta-ai-tab"
        aria-controls="rotta-ai-questions"
        :aria-selected="!showsAnalysis()"
        :tabindex="showsAnalysis() ? -1 : 0"
        @click="openTab('questions')"
        @keydown="onTabKeydown"
      >
        {{ t('CONVERSATION.COPILOT.TABS.QUESTIONS') }}
      </button>
    </div>
    <section
      v-if="hasBrief()"
      v-show="showsAnalysis()"
      id="rotta-ai-analysis"
      role="tabpanel"
      aria-labelledby="rotta-ai-tab-analysis"
      tabindex="0"
      class="rotta-ai-analysis"
    >
      <slot name="automatic-brief" />
    </section>
    <div
      v-show="!showsAnalysis()"
      id="rotta-ai-questions"
      ref="chatContainer"
      :role="hasBrief() ? 'tabpanel' : undefined"
      :aria-labelledby="hasBrief() ? 'rotta-ai-tab-questions' : undefined"
      class="rotta-ai-questions"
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
        class="flex flex-col gap-5 flex-1 w-full min-w-0"
      >
        <button
          v-if="hasOlderHistory"
          type="button"
          class="rotta-ai-older"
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
          class="rounded-xl border border-n-weak bg-n-alpha-1 p-3 text-n-slate-12"
        >
          <p class="m-0">{{ responseError }}</p>
          <button
            type="button"
            data-conversation-ai-refresh
            class="mt-2 text-n-blue-11 font-medium"
            @click="emit('refreshResponse')"
          >
            {{ $t('CONVERSATION.COPILOT.CHECK_RESPONSE') }}
          </button>
        </div>
      </div>
      <CopilotLoader
        v-else-if="historyLoading || (conversationAiMode && responsePending)"
      />
      <div v-else-if="conversationAiMode" class="rotta-ai-start">
        <p class="rotta-ai-start__title">
          {{ t('CONVERSATION.COPILOT.START_TITLE') }}
        </p>
        <p class="rotta-ai-start__text">
          {{ t('CONVERSATION.COPILOT.PERSONAL_EMPTY') }}
        </p>
        <ul v-if="conversationId" class="rotta-ai-start__list">
          <li v-for="shortcut in shortcuts" :key="shortcut.mode">
            <button
              type="button"
              class="rotta-ai-start__item"
              :disabled="shortcutsDisabled"
              @click="useShortcut(shortcut.mode)"
            >
              <span class="rotta-ai-start__icon" aria-hidden="true">
                <i :class="shortcut.icon" class="size-4" />
              </span>
              <span class="rotta-ai-start__copy">
                <span class="rotta-ai-start__label">
                  {{ t(shortcutKey(shortcut.mode, 'LABEL')) }}
                </span>
                <span class="rotta-ai-start__hint">
                  {{ t(shortcutKey(shortcut.mode, 'HINT')) }}
                </span>
              </span>
              <i
                class="i-lucide-chevron-right size-4 rotta-ai-start__go"
                aria-hidden="true"
              />
            </button>
          </li>
        </ul>
      </div>
      <CopilotEmptyState
        v-else
        :has-assistants="canUseConversationAiInput"
        :can-suggest-reply="canSuggestReply"
        @use-suggestion="sendMessage"
      />
    </div>

    <div class="rotta-ai-composer">
      <div
        v-if="
          conversationAiMode &&
          conversationId &&
          (hasMessages || showsAnalysis())
        "
        class="rotta-ai-chips"
        role="group"
        :aria-label="t('CONVERSATION.COPILOT.TABS.SHORTCUTS')"
      >
        <button
          v-for="shortcut in shortcuts"
          :key="shortcut.mode"
          type="button"
          :disabled="shortcutsDisabled"
          class="rotta-ai-chip"
          @click="useShortcut(shortcut.mode)"
        >
          <i :class="shortcut.icon" class="size-3.5" aria-hidden="true" />
          {{ t(shortcutKey(shortcut.mode, 'LABEL')) }}
        </button>
      </div>
      <CopilotInput
        v-if="canUseConversationAiInput"
        :key="conversationAiMode ? conversationId : 'copilot'"
        class="w-full"
        :placeholder="
          conversationAiMode
            ? t('CONVERSATION.COPILOT.ASK_PLACEHOLDER')
            : undefined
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
        <span
          v-if="conversationAiMode"
          class="rotta-ai-composer__note"
          :title="$t('CONVERSATION.COPILOT.CONVERSATION_AI_DESCRIPTION')"
        >
          <i class="i-lucide-lock size-3" aria-hidden="true" />
          {{ t('CONVERSATION.COPILOT.PRIVATE') }}
        </span>
      </div>
    </div>
  </div>
</template>

<style scoped>
.rotta-ai {
  letter-spacing: -0.006em;
}

/* Segmented control, as in iOS: one sliding choice, never two scrolls. */
.rotta-ai-tabs {
  display: grid;
  flex-shrink: 0;
  grid-template-columns: 1fr 1fr;
  gap: 0.125rem;
  margin: 0.25rem 1rem 0.5rem;
  padding: 0.1875rem;
  border-radius: 0.625rem;
  background: rgb(118 118 128 / 0.12);
}

.rotta-ai-tab {
  position: relative;
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 0.375rem;
  height: 1.875rem;
  border: 0;
  border-radius: 0.4375rem;
  @apply text-n-slate-11;
  background: transparent;
  font-size: 0.8125rem;
  font-weight: 500;
  cursor: pointer;
  transition:
    background-color 0.18s ease,
    color 0.18s ease,
    box-shadow 0.18s ease;
}

.rotta-ai-tab[aria-selected='true'] {
  @apply text-n-slate-12 bg-n-solid-1;
  font-weight: 600;
  box-shadow:
    0 3px 8px rgb(0 0 0 / 0.08),
    0 1px 1px rgb(0 0 0 / 0.04);
}

.rotta-ai-tab:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 1px;
}

.rotta-ai-tab__dot {
  width: 0.4375rem;
  height: 0.4375rem;
  border-radius: 999px;
  background: rgb(var(--brand));
}

.rotta-ai-analysis,
.rotta-ai-questions {
  flex: 1;
  min-height: 0;
  overflow-y: auto;
  overscroll-behavior: contain;
}

.rotta-ai-analysis {
  padding: 0.25rem 1rem 1.25rem;
}

.rotta-ai-analysis:focus-visible {
  outline: none;
}

.rotta-ai-questions {
  display: flex;
  align-items: flex-start;
  padding: 0.75rem 1rem 1rem;
}

.rotta-ai-older {
  align-self: center;
  padding: 0.25rem 0.75rem;
  border: 0;
  border-radius: 999px;
  @apply bg-n-alpha-2 text-n-slate-11;
  font-size: 0.75rem;
  font-weight: 500;
  cursor: pointer;
}

.rotta-ai-start {
  display: flex;
  flex-direction: column;
  width: 100%;
  margin-top: auto;
}

.rotta-ai-start__title {
  margin: 0;
  @apply text-n-slate-12;
  font-size: 0.9375rem;
  font-weight: 600;
  letter-spacing: -0.01em;
}

.rotta-ai-start__text {
  margin: 0.25rem 0 0.875rem;
  @apply text-n-slate-11;
  font-size: 0.8125rem;
  line-height: 1.45;
}

.rotta-ai-start__list {
  margin: 0;
  padding: 0;
  overflow: hidden;
  list-style: none;
  @apply bg-n-solid-1 border border-n-weak;
  border-radius: 0.875rem;
}

.rotta-ai-start__list li + li {
  @apply border-t border-n-weak;
}

.rotta-ai-start__item {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  width: 100%;
  padding: 0.6875rem 0.875rem;
  border: 0;
  background: transparent;
  text-align: start;
  cursor: pointer;
}

.rotta-ai-start__item:hover:not(:disabled) {
  @apply bg-n-alpha-1;
}

.rotta-ai-start__item:disabled {
  cursor: default;
  opacity: 0.55;
}

.rotta-ai-start__icon {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 2rem;
  height: 2rem;
  border-radius: 0.5625rem;
  color: rgb(var(--brand));
  background: rgb(var(--brand) / 0.1);
}

.rotta-ai-start__copy {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0;
}

.rotta-ai-start__label {
  @apply text-n-slate-12;
  font-size: 0.8125rem;
  font-weight: 600;
  line-height: 1.25rem;
}

.rotta-ai-start__hint {
  @apply text-n-slate-10;
  font-size: 0.75rem;
  line-height: 1.1rem;
}

.rotta-ai-start__go {
  flex-shrink: 0;
  @apply text-n-slate-9;
}

.rotta-ai-composer {
  display: flex;
  flex-direction: column;
  flex-shrink: 0;
  gap: 0.5rem;
  padding: 0.625rem 0.75rem 0.75rem;
  @apply border-t border-n-weak;
}

/* One line of shortcuts that scrolls sideways instead of taking rows. */
.rotta-ai-chips {
  display: flex;
  gap: 0.375rem;
  margin: 0 -0.75rem;
  padding: 0 0.75rem;
  overflow-x: auto;
  scrollbar-width: none;
}

.rotta-ai-chips::-webkit-scrollbar {
  display: none;
}

.rotta-ai-chip {
  display: inline-flex;
  flex-shrink: 0;
  align-items: center;
  gap: 0.3rem;
  height: 1.75rem;
  padding: 0 0.7rem;
  border: 0;
  border-radius: 999px;
  @apply text-n-slate-12;
  background: rgb(118 118 128 / 0.12);
  font-size: 0.75rem;
  font-weight: 500;
  white-space: nowrap;
  cursor: pointer;
  transition:
    background-color 0.15s ease,
    transform 0.1s ease;
}

.rotta-ai-chip i {
  color: rgb(var(--brand));
}

.rotta-ai-chip:hover:not(:disabled) {
  background: rgb(var(--brand) / 0.14);
}

.rotta-ai-chip:active:not(:disabled) {
  transform: scale(0.97);
}

.rotta-ai-chip:disabled {
  cursor: default;
  opacity: 0.5;
}

.rotta-ai-chip:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 1px;
}

.rotta-ai-composer__bar {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  min-width: 0;
  padding: 0 0.25rem;
}

.rotta-ai-composer__note {
  display: inline-flex;
  flex: 1;
  align-items: center;
  justify-content: flex-end;
  gap: 0.25rem;
  min-width: 0;
  overflow: hidden;
  @apply text-n-slate-10;
  font-size: 0.6875rem;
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

/* iOS switch: a visible grey track when off, green when on. */
.rotta-ai-deep__track {
  position: relative;
  display: inline-block;
  flex-shrink: 0;
  width: 1.875rem;
  height: 1.125rem;
  border-radius: 999px;
  background: rgb(120 120 128 / 0.32);
  transition: background-color 0.2s ease;
}

.rotta-ai-deep__thumb {
  position: absolute;
  top: 0.125rem;
  left: 0.125rem;
  width: 0.875rem;
  height: 0.875rem;
  border-radius: 999px;
  background: #fff;
  box-shadow:
    0 2px 4px rgb(0 0 0 / 0.18),
    0 0 1px rgb(0 0 0 / 0.12);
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
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
  border-radius: 6px;
}

@media (prefers-reduced-motion: reduce) {
  .rotta-ai-tab,
  .rotta-ai-chip,
  .rotta-ai-deep__track,
  .rotta-ai-deep__thumb {
    transition: none;
  }
}
</style>
