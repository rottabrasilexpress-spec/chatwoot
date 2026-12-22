<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, nextTick, onMounted, ref, watch } from 'vue';
import {
  SHORTCUTS,
  formatAnswer,
  formatSeconds,
  messageTime,
} from 'dashboard/helper/rottaAi';
import AiAnswer from './AiAnswer.vue';

// The questions and answers about one client, with the answer being written.
const props = defineProps({
  ai: { type: Object, required: true },
  conversationId: { type: [Number, String], default: null },
  clientName: { type: String, default: '' },
});
const emit = defineEmits(['ask', 'use', 'openWindow', 'correct', 'openMemory']);

const list = ref(null);
const messages = computed(() => props.ai.messages.value);
const outgoing = computed(() => props.ai.outgoing.value);
const pending = computed(() => props.ai.pending.value);
const progress = computed(() => props.ai.progress.value);
const isEmpty = computed(() => !messages.value.length && !outgoing.value);
const firstName = computed(() => props.clientName.trim().split(/\s+/)[0] || '');

// Follows the conversation only while the person is at the end of it.
let pinned = true;
const onScroll = () => {
  const { scrollTop, scrollHeight, clientHeight } = list.value;
  pinned = scrollHeight - scrollTop - clientHeight < 60;
};
const toEnd = async (force = false) => {
  if (!force && !pinned) return;
  await nextTick();
  if (list.value) list.value.scrollTop = list.value.scrollHeight;
  pinned = true;
};
onMounted(() => toEnd(true));
watch(
  () => props.conversationId,
  () => toEnd(true)
);
watch(
  () => messages.value.at(-1)?.id,
  () => toEnd(true)
);
watch(
  () => outgoing.value?.text,
  () => toEnd(true)
);
watch(
  () => [progress.value?.text, progress.value?.step],
  () => toEnd()
);

const older = async () => {
  const before = list.value.scrollHeight - list.value.scrollTop;
  pinned = false;
  try {
    await props.ai.loadOlder();
  } catch {
    return;
  }
  await nextTick();
  if (list.value) list.value.scrollTop = list.value.scrollHeight - before;
};
defineExpose({ toEnd });
</script>

<template>
  <div ref="list" class="ai-chat" @scroll.passive="onScroll">
    <div v-if="ai.failed.value" class="ai-chat__state" role="alert">
      <p>Não consegui abrir a conversa com a IA.</p>
      <button type="button" class="fin-btn is-soft" @click="ai.load()">
        Tentar de novo
      </button>
    </div>
    <div
      v-else-if="ai.loading.value && isEmpty"
      class="ai-chat__state"
      role="status"
    >
      <span
        class="i-lucide-loader-circle size-5 animate-spin"
        aria-label="Carregando"
      />
    </div>
    <div v-else-if="isEmpty" class="ai-start">
      <h2>
        {{
          firstName
            ? `O que você precisa sobre ${firstName}?`
            : 'O que você precisa?'
        }}
      </h2>
      <p>
        Já li a conversa inteira. Posso montar textos, conferir dados e preparar
        ações; nada acontece sem você aprovar.
      </p>
      <div class="ai-start__list">
        <button
          v-for="item in SHORTCUTS"
          :key="item.key"
          type="button"
          @click="emit('ask', item.prompt)"
        >
          <span :class="item.icon" class="size-4" aria-hidden="true" />
          {{ item.label }}
        </button>
      </div>
    </div>
    <template v-else>
      <button
        v-if="ai.hasOlder.value"
        type="button"
        class="fin-btn is-plain ai-chat__older"
        :disabled="ai.loading.value"
        @click="older"
      >
        Ver perguntas anteriores
      </button>
      <template v-for="record in messages" :key="record.id">
        <div v-if="record.message_type === 'user'" class="ai-ask">
          <span v-if="record.message.voice_seconds" class="ai-ask__voice">
            <span class="i-lucide-mic size-3.5" aria-hidden="true" />
            {{ formatSeconds(record.message.voice_seconds) }}
          </span>
          <p>{{ record.message.content }}</p>
          <time>{{ messageTime(record.created_at) }}</time>
        </div>
        <AiAnswer
          v-else
          :record="record"
          :conversation-id="conversationId"
          :is-last="record.id === messages.at(-1)?.id"
          @use="emit('use', $event)"
          @open-window="emit('openWindow', $event)"
          @correct="emit('correct')"
          @open-memory="emit('openMemory')"
        />
      </template>
      <div v-if="outgoing" class="ai-ask is-sending">
        <span v-if="outgoing.voiceSeconds" class="ai-ask__voice">
          <span class="i-lucide-mic size-3.5" aria-hidden="true" />
          {{ formatSeconds(outgoing.voiceSeconds) }}
        </span>
        <p>{{ outgoing.text }}</p>
      </div>
      <div v-if="pending" class="ai-live" aria-live="polite">
        <template v-if="ai.request.value?.late">
          <p class="ai-warn">
            <span class="i-lucide-clock-alert size-4" aria-hidden="true" />
            <span>A resposta está demorando mais que o normal.</span>
          </p>
          <button
            type="button"
            class="fin-btn is-soft"
            @click="ai.stopWaiting()"
          >
            Parar de esperar
          </button>
        </template>
        <template v-else>
          <div
            v-if="progress?.text"
            v-dompurify-html="formatAnswer(progress.text)"
            class="ai-prose"
          />
          <p class="ai-live__step">
            <span class="ai-live__dots" aria-hidden="true">
              <i />
              <i />
              <i />
            </span>
            {{ progress?.step || 'Lendo a conversa' }}
          </p>
        </template>
      </div>
    </template>
  </div>
</template>

<style scoped>
.ai-chat {
  display: flex;
  flex: 1 1 auto;
  flex-direction: column;
  gap: 1rem;
  min-height: 0;
  padding: 1rem;
  overflow-y: auto;
  overscroll-behavior: contain;
  scrollbar-width: thin;
}

.ai-chat__state {
  display: grid;
  gap: 0.75rem;
  place-items: center;
  margin: auto;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.ai-chat__older {
  align-self: center;
}

.ai-ask {
  align-self: flex-end;
  max-width: 85%;
  padding: 0.5rem 0.8125rem;
  background: var(--f-accent-soft);
  border-radius: 1.125rem 1.125rem 0.3rem;
}

.ai-ask p {
  margin: 0;
  font-size: 0.875rem;
  line-height: 1.45;
  overflow-wrap: anywhere;
  white-space: pre-wrap;
}

.ai-ask time {
  display: block;
  margin-top: 0.125rem;
  font-size: 0.6875rem;
  color: var(--f-ink-3);
  text-align: end;
}

.ai-ask__voice {
  display: inline-flex;
  gap: 0.25rem;
  align-items: center;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-accent);
}

.ai-ask.is-sending {
  opacity: 0.75;
}

.ai-live {
  display: grid;
  gap: 0.5rem;
  justify-items: start;
}

.ai-live__step {
  display: inline-flex;
  gap: 0.5rem;
  align-items: center;
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.ai-live__dots {
  display: inline-flex;
  gap: 3px;
}

.ai-live__dots i {
  width: 5px;
  height: 5px;
  background: var(--f-accent);
  border-radius: 999px;
  animation: ai-dot 1.1s ease-in-out infinite;
}

.ai-live__dots i:nth-child(2) {
  animation-delay: 140ms;
}

.ai-live__dots i:nth-child(3) {
  animation-delay: 280ms;
}

@keyframes ai-dot {
  0%,
  70%,
  100% {
    opacity: 0.3;
  }

  35% {
    opacity: 1;
  }
}

.ai-start {
  display: grid;
  gap: 0.5rem;
  margin-block: auto;
}

.ai-start h2 {
  margin: 0;
  font-size: 1.25rem;
  font-weight: 650;
  line-height: 1.2;
  letter-spacing: -0.02em;
  text-wrap: balance;
}

.ai-start p {
  max-width: 34ch;
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.5;
  color: var(--f-ink-2);
}

.ai-start__list {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  margin-top: 0.625rem;
}

.ai-start__list button {
  display: inline-flex;
  gap: 0.4375rem;
  align-items: center;
  min-height: 2.25rem;
  padding: 0 0.875rem;
  font-size: 0.8125rem;
  font-weight: 600;
  color: var(--f-ink);
  background: var(--f-card);
  border: 0;
  border-radius: 999px;
  box-shadow: 0 0 0 0.5px var(--f-line);
  transition: transform 120ms var(--f-ease);
}

.ai-start__list button:active {
  transform: scale(0.97);
}

.ai-start__list button > span {
  color: var(--f-accent);
}
</style>
