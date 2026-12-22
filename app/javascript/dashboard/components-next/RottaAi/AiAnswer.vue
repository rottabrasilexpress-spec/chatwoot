<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, reactive, ref } from 'vue';
import { useAlert } from 'dashboard/composables';
import { useStore } from 'dashboard/composables/store';
import RottaAiAPI from 'dashboard/api/rottaAi';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { formatAnswer, messageTime } from 'dashboard/helper/rottaAi';
import {
  shouldCheckDraft,
  withTimeout,
} from 'dashboard/helper/rottaDivergence';
import RottaDivergenceAlert from 'dashboard/components-next/RottaHub/RottaDivergenceAlert.vue';
import AiActionCard from './AiActionCard.vue';
import AiTextCard from './AiTextCard.vue';

// One answer: what the AI said, the pieces it delivered, the actions waiting
// for approval and what it learned.
const props = defineProps({
  record: { type: Object, required: true },
  conversationId: { type: [Number, String], required: true },
  isLast: { type: Boolean, default: false },
});
const emit = defineEmits(['use', 'openWindow', 'correct', 'openMemory']);

const store = useStore();
const message = computed(() => props.record.message || {});
const html = computed(() => formatAnswer(message.value.content));
const texts = computed(() => {
  if (message.value.texts) return message.value.texts;
  // Answers from before the cards existed.
  return message.value.suggested_reply
    ? [
        {
          id: 'antigo',
          title: 'Resposta sugerida',
          audience: 'cliente',
          body: message.value.suggested_reply,
        },
      ]
    : [];
});
const actions = computed(() => message.value.actions || []);
const waiting = computed(() =>
  actions.value.filter(action => action.state === 'pending')
);
const failed = computed(() => message.value.consultation_status === 'failed');

const busy = reactive(new Set());
const divergenceAlert = ref(null);
const approvingAll = ref(false);

const decide = async (action, decision, text = '') => {
  if (busy.has(action.id)) return false;
  busy.add(action.id);
  try {
    const { data } = await RottaAiAPI.decide({
      messageId: props.record.id,
      actionId: action.id,
      decision,
      text,
    });
    store.dispatch('copilotMessages/upsert', data);
    const now = data.message.actions.find(item => item.id === action.id);
    return now?.state !== 'failed';
  } catch (error) {
    useAlert(
      error?.response?.data?.error ||
        'Não consegui fazer isso agora. Tente de novo.'
    );
    return false;
  } finally {
    busy.delete(action.id);
  }
};

// The same lock of the message field: a message that contradicts the
// conversation is shown before it goes. If the check fails, it goes.
const passesLock = async (action, text) => {
  if (!shouldCheckDraft(text)) return true;
  let items = [];
  busy.add(action.id);
  try {
    const { data } = await withTimeout(
      RottaHubAPI.divergenceCheck(props.conversationId, text)
    );
    items = Array.isArray(data?.divergences) ? data.divergences : [];
  } catch {
    items = [];
  } finally {
    busy.delete(action.id);
  }
  if (!items.length) return true;
  if ((await divergenceAlert.value?.open(items)) !== 'send') return false;
  RottaHubAPI.divergenceOverride(props.conversationId, items).catch(() => {});
  return true;
};
const approve = async (action, text = '') => {
  if (busy.has(action.id)) return false;
  if (action.type === 'mensagem') {
    const outgoing = String(text || action.params.text).trim();
    if (!(await passesLock(action, outgoing))) return false;
  }
  return decide(action, 'approve', text);
};
const approveAll = async () => {
  approvingAll.value = true;
  try {
    // In order: the next one only starts after the previous went through.
    // eslint-disable-next-line no-restricted-syntax
    for (const action of [...waiting.value]) {
      // eslint-disable-next-line no-await-in-loop
      if (!(await approve(action))) break;
    }
  } finally {
    approvingAll.value = false;
  }
};

const useText = text => {
  emit('use', text);
  if (text.id === 'antigo') return;
  RottaAiAPI.textUsed(props.record.id, text.id)
    .then(({ data }) => store.dispatch('copilotMessages/upsert', data))
    .catch(() => {});
};
const rate = async rating => {
  const next = message.value.rating === rating ? null : rating;
  if (next === 'down') emit('correct');
  try {
    const { data } = await RottaAiAPI.rate(props.record.id, next);
    store.dispatch('copilotMessages/upsert', data);
  } catch {
    // Not worth interrupting anyone.
  }
};
const copyAnswer = async () => {
  await copyTextToClipboard(message.value.content);
  useAlert('Resposta copiada.');
};
</script>

<template>
  <div class="ai-answer" :class="{ 'is-last': isLast }">
    <p v-if="failed" class="ai-warn is-error" role="alert">
      <span class="i-lucide-circle-x size-4" aria-hidden="true" />
      <span>{{ message.content }}</span>
    </p>
    <div v-else v-dompurify-html="html" class="ai-prose" />

    <AiTextCard
      v-for="text in texts"
      :key="text.id"
      :text="text"
      @use="useText"
    />

    <AiActionCard
      v-for="action in actions"
      :key="action.id"
      :action="action"
      :busy="busy.has(action.id)"
      @approve="approve(action, $event)"
      @reject="decide(action, 'reject')"
      @undo="decide(action, 'undo')"
      @open="emit('openWindow', action.params.window)"
    />
    <RottaDivergenceAlert v-if="waiting.length" ref="divergenceAlert" />
    <button
      v-if="waiting.length > 1"
      type="button"
      class="fin-btn is-good ai-answer__all"
      :disabled="approvingAll"
      @click="approveAll"
    >
      <span class="i-lucide-check-check size-4" aria-hidden="true" />
      Aprovar os {{ waiting.length }}
    </button>

    <button
      v-for="item in message.learned || []"
      :key="item.id"
      type="button"
      class="ai-learned"
      title="Ver o que a IA aprendeu"
      @click="emit('openMemory')"
    >
      <span class="i-lucide-bookmark-check size-4" aria-hidden="true" />
      <span><strong>Aprendi:</strong> {{ item.body }}</span>
    </button>

    <div v-if="!failed" class="ai-answer__tools">
      <span>{{ messageTime(record.created_at) }}</span>
      <button
        type="button"
        aria-label="Copiar resposta"
        title="Copiar"
        @click="copyAnswer"
      >
        <span class="i-lucide-copy size-3.5" aria-hidden="true" />
      </button>
      <button
        type="button"
        aria-label="Boa resposta"
        title="Boa resposta"
        :aria-pressed="message.rating === 'up'"
        @click="rate('up')"
      >
        <span class="i-lucide-thumbs-up size-3.5" aria-hidden="true" />
      </button>
      <button
        type="button"
        aria-label="Corrigir a resposta"
        title="Corrigir e ensinar"
        :aria-pressed="message.rating === 'down'"
        @click="rate('down')"
      >
        <span class="i-lucide-thumbs-down size-3.5" aria-hidden="true" />
      </button>
    </div>
  </div>
</template>

<style scoped>
.ai-answer {
  display: grid;
  gap: 0.625rem;
  min-width: 0;
}

.ai-answer__all {
  justify-self: end;
}

.ai-learned {
  display: flex;
  gap: 0.5rem;
  align-items: flex-start;
  padding: 0.5rem 0.75rem;
  font-size: 0.8125rem;
  line-height: 1.4;
  color: var(--f-sage);
  text-align: start;
  background: var(--f-sage-soft);
  border: 0;
  border-radius: 0.75rem;
}

.ai-learned > span:first-child {
  flex: 0 0 auto;
  margin-top: 0.0625rem;
}

.ai-answer__tools {
  display: flex;
  gap: 0.125rem;
  align-items: center;
  height: 1.5rem;
  margin-top: -0.25rem;
  font-size: 0.6875rem;
  color: var(--f-ink-3);
}

.ai-answer__tools > span {
  margin-inline-end: 0.375rem;
}

.ai-answer__tools button {
  display: grid;
  width: 1.75rem;
  height: 1.75rem;
  padding: 0;
  place-items: center;
  color: inherit;
  background: transparent;
  border: 0;
  border-radius: 999px;
}

.ai-answer__tools button[aria-pressed='true'] {
  color: var(--f-accent);
  background: var(--f-accent-soft);
}

@media (hover: hover) and (pointer: fine) {
  .ai-answer__tools button:hover {
    color: var(--f-ink);
    background: var(--f-field);
  }
}

@media (pointer: coarse) {
  .ai-answer__tools button {
    width: 2.25rem;
    height: 2.25rem;
  }
}
</style>
