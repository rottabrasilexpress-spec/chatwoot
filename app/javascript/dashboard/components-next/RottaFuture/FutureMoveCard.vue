<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import FutureMoveActions from './FutureMoveActions.vue';
import MoveLeaf from './MoveLeaf.vue';
import {
  futureMove,
  futureMoveRevision,
} from 'dashboard/composables/useFutureMove';
import {
  dayOf,
  distance,
  FUTURE_LABEL,
  moveReason,
  moveTitle,
  nextStep,
  shortDay,
} from 'dashboard/helper/rottaFutureMove';
import { todayInBrazil } from 'dashboard/helper/rottaPickup';

// The client's place in "Mudança futura", in the profile: the date, who said
// it and what happens next.
const props = defineProps({
  conversationId: { type: [Number, String], required: true },
  labels: { type: Array, default: () => [] },
  // An invented client, for the notice that teaches this card (NewsDemo.vue).
  sample: { type: Object, default: null },
});

const REFRESH_MS = 60000;
const row = ref(props.sample);
const state = ref(props.sample ? 'ready' : 'idle');
const today = ref(todayInBrazil());
let timer = null;

const isFuture = computed(() => props.labels.includes(FUTURE_LABEL));
const title = computed(() => moveTitle(row.value || {}));
const away = computed(() =>
  distance(row.value?.date, today.value, row.value?.precision)
);
const step = computed(() => nextStep(row.value, today.value));

const load = async () => {
  if (props.sample || !isFuture.value || document.hidden) return;
  const id = props.conversationId;
  if (!row.value) state.value = 'loading';
  try {
    const rows = await futureMove.list(id);
    if (id !== props.conversationId) return;
    today.value = todayInBrazil();
    row.value = rows[0] || null;
    state.value = 'ready';
  } catch {
    if (id === props.conversationId && !row.value) state.value = 'error';
  }
};

watch(
  () => [props.conversationId, isFuture.value],
  ([id], [oldId] = []) => {
    if (props.sample) return;
    if (id !== oldId || !isFuture.value) row.value = null;
    load();
  },
  { immediate: true }
);
watch(futureMoveRevision, load);
onMounted(() => {
  if (props.sample) return;
  timer = setInterval(load, REFRESH_MS);
  document.addEventListener('visibilitychange', load);
});
onBeforeUnmount(() => {
  clearInterval(timer);
  document.removeEventListener('visibilitychange', load);
});
</script>

<template>
  <section
    v-if="sample || (isFuture && state !== 'idle')"
    class="rotta-fin fmc"
    aria-labelledby="rotta-future-title"
  >
    <header>
      <h4 id="rotta-future-title">Mudança futura</h4>
      <span v-if="row?.touch" class="fmc__count">
        {{ row.touch === 1 ? '1 mensagem' : `${row.touch} mensagens` }}
      </span>
    </header>

    <p v-if="state === 'loading'" class="fmc__quiet" role="status">
      Lendo a fila…
    </p>
    <p v-else-if="state === 'error'" class="fmc__step is-problem" role="status">
      <span class="i-lucide-triangle-alert size-3.5" aria-hidden="true" />
      <span>
        Não consegui ler a fila agora.
        <button type="button" class="fmc__link" @click="load">
          Tentar de novo
        </button>
      </span>
    </p>

    <template v-else-if="row">
      <div class="fmc__when">
        <MoveLeaf :date="row.date || ''" :precision="row.precision || 'none'" />
        <div>
          <strong>{{ title }}</strong>
          <span v-if="away" class="fmc__away">{{ away }}</span>
          <p class="fmc__quiet">{{ moveReason(row) }}</p>
        </div>
      </div>

      <p class="fmc__step" :class="`is-${step.tone}`">
        <span
          class="size-3.5"
          :class="{
            'i-lucide-clock-3': step.tone === 'calm',
            'i-lucide-hand': step.tone === 'wait',
            'i-lucide-triangle-alert': step.tone === 'problem',
          }"
          aria-hidden="true"
        />
        <span>{{ step.text }}</span>
      </p>

      <details v-if="row.last_message && row.touch" class="fmc__last">
        <summary>
          Última mensagem, {{ shortDay(dayOf(row.last_sent_at)) }}
        </summary>
        <p>{{ row.last_message }}</p>
      </details>

      <FutureMoveActions :row="row" :sample="Boolean(sample)" />
    </template>
  </section>
</template>

<style src="../RottaPayments/tokens.css"></style>

<style src="./future.css"></style>

<style scoped>
.fmc {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  margin: 0.75rem 1rem 0;
  padding: 0.75rem;
  @apply bg-n-solid-2 border border-n-weak;
  border-radius: 0.875rem;
}

.fmc header {
  display: flex;
  align-items: center;
  justify-content: space-between;
}

.fmc h4 {
  margin: 0;
  color: var(--f-ink);
  font-size: 0.8125rem;
  font-weight: 600;
}

.fmc__count {
  color: var(--f-ink-2);
  font-size: 0.75rem;
}

.fmc__when {
  display: flex;
  gap: 0.75rem;
  align-items: center;
}

.fmc__when strong {
  color: var(--f-ink);
  font-size: 0.9375rem;
  font-weight: 650;
}

.fmc__away {
  margin-inline-start: 0.5rem;
  color: var(--f-ink-2);
  font-size: 0.75rem;
}

.fmc__quiet {
  margin: 0.1rem 0 0;
  color: var(--f-ink-2);
  font-size: 0.75rem;
  line-height: 1.4;
  overflow-wrap: anywhere;
}

.fmc__step {
  display: flex;
  gap: 0.45rem;
  margin: 0;
  padding: 0.55rem 0.65rem;
  color: var(--f-ink);
  font-size: 0.78rem;
  line-height: 1.4;
  background: var(--f-field);
  border-radius: 0.625rem;
}

.fmc__step > .size-3\.5 {
  flex-shrink: 0;
  margin-top: 0.12rem;
}

.fmc__step.is-wait {
  color: var(--f-amber);
  background: var(--f-amber-soft);
}

.fmc__step.is-problem {
  color: var(--f-brick);
  background: var(--f-brick-soft);
}

.fmc__link {
  padding: 0;
  color: inherit;
  font-weight: 600;
  text-decoration: underline;
  text-underline-offset: 2px;
  background: transparent;
  border: 0;
}

.fmc__last summary {
  color: var(--f-ink-2);
  font-size: 0.75rem;
  font-weight: 600;
  cursor: pointer;
}

.fmc__last p {
  margin: 0.35rem 0 0;
  color: var(--f-ink);
  font-size: 0.78rem;
  line-height: 1.45;
}
</style>
