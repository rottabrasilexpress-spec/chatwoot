<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, nextTick, onMounted, ref } from 'vue';
import { useAlert } from 'dashboard/composables';
import {
  closeFutureMove,
  futureMove,
  futureMoveError,
  futureMoveSheet,
} from 'dashboard/composables/useFutureMove';
import {
  distance,
  futurePlan,
  isDay,
  monthChoices,
  shortDay,
  suggestMove,
} from 'dashboard/helper/rottaFutureMove';
import { todayInBrazil } from 'dashboard/helper/rottaPickup';

// "Quando vai ser a mudança?": the day, only the month, or not known yet. The
// date decides when the messages leave, shown before saving.
const today = todayInBrazil();
const months = monthChoices(today);
const MODES = [
  { key: 'day', label: 'Dia certo' },
  { key: 'month', label: 'Só o mês' },
  { key: 'none', label: 'Sem data' },
];

const known = isDay(futureMoveSheet.row?.date)
  ? {
      date: futureMoveSheet.row.date,
      precision: futureMoveSheet.row.precision,
    }
  : suggestMove(futureMoveSheet.suggestion, today);
const mode = ref(known.precision === 'none' ? 'month' : known.precision);
const day = ref(known.precision === 'day' ? known.date : '');
const month = ref(
  known.precision === 'month' ? `${known.date.slice(0, 7)}-01` : ''
);
const saving = ref(false);
const error = ref('');
const dialog = ref(null);
const dayInput = ref(null);

const choice = computed(() => {
  if (mode.value === 'day') return { date: day.value, precision: 'day' };
  if (mode.value === 'month') return { date: month.value, precision: 'month' };
  return { date: null, precision: 'none' };
});
const lastDay = `${Number(today.slice(0, 4)) + 3}-12-31`;
const valid = computed(
  () =>
    mode.value === 'none' ||
    (isDay(choice.value.date) &&
      choice.value.date <= lastDay &&
      (mode.value === 'month' || choice.value.date >= today))
);
const steps = computed(() =>
  valid.value ? futurePlan(choice.value, today) : []
);
const stepText = (step, index) => {
  if (step.kind === 'ask') return 'pergunto o mês da mudança';
  if (step.kind === 'move')
    return mode.value === 'month' ? 'começa o mês da mudança' : 'mudança';
  return index
    ? 'segunda mensagem, se ele não responder'
    : 'ofereço atualizar o orçamento';
};

const pickMode = async key => {
  mode.value = key;
  error.value = '';
  if (key !== 'day') return;
  await nextTick();
  dayInput.value?.focus();
};

const close = () => {
  if (!saving.value) closeFutureMove();
};

const save = async () => {
  if (!valid.value || saving.value) return;
  saving.value = true;
  error.value = '';
  try {
    await futureMove.set(futureMoveSheet.conversationId, choice.value);
    useAlert('Data guardada. A mensagem sai sozinha no dia certo.');
    closeFutureMove();
  } catch (failure) {
    error.value = futureMoveError(failure);
  } finally {
    saving.value = false;
  }
};

onMounted(() => dialog.value?.showModal());
</script>

<template>
  <Teleport to="body">
    <dialog
      ref="dialog"
      class="rotta-fin fms"
      aria-labelledby="future-move-title"
      @cancel.prevent="close"
      @click.self="close"
    >
      <form class="fms__form" @submit.prevent="save">
        <header>
          <h2 id="future-move-title">Quando vai ser a mudança?</h2>
          <p v-if="futureMoveSheet.name">{{ futureMoveSheet.name }}</p>
        </header>

        <div class="fms__modes" role="radiogroup" aria-label="O que ele disse">
          <button
            v-for="item in MODES"
            :key="item.key"
            type="button"
            role="radio"
            :aria-checked="mode === item.key"
            :class="{ 'is-on': mode === item.key }"
            @click="pickMode(item.key)"
          >
            {{ item.label }}
          </button>
        </div>

        <label v-if="mode === 'day'" class="fms__day">
          <span>Dia da mudança</span>
          <input
            ref="dayInput"
            v-model="day"
            type="date"
            :min="today"
            :max="lastDay"
          />
        </label>

        <div
          v-else-if="mode === 'month'"
          class="fms__months"
          role="radiogroup"
          aria-label="Mês da mudança"
        >
          <button
            v-for="item in months"
            :key="item.value"
            type="button"
            role="radio"
            :aria-checked="month === item.value"
            :aria-label="`${item.name} de ${item.year}`"
            :class="{ 'is-on': month === item.value }"
            @click="month = item.value"
          >
            {{ item.name.slice(0, 3) }}
            <small>{{ item.year }}</small>
          </button>
        </div>

        <p v-else class="fms__unknown">
          Tudo bem. Daqui a 30 dias eu pergunto o mês para ele, sem cobrar.
        </p>

        <ol v-if="mode !== 'none'" class="fms__plan" aria-live="polite">
          <li v-if="!steps.length" class="is-empty">
            {{
              mode === 'day' && day && day < today
                ? 'Esse dia já passou.'
                : 'Escolha a data para ver quando as mensagens saem.'
            }}
          </li>
          <li
            v-for="(step, index) in steps"
            :key="step.kind + step.day"
            :class="`is-${step.kind}`"
          >
            <span class="fms__dot" aria-hidden="true" />
            <strong>{{ shortDay(step.day) }}</strong>
            <span>{{ stepText(step, index) }}</span>
            <small v-if="step.kind === 'move'">
              {{ distance(step.day, today, mode) }}
            </small>
          </li>
        </ol>

        <p v-if="error" class="fms__error" role="alert">{{ error }}</p>

        <footer>
          <button
            type="button"
            class="fin-btn"
            :disabled="saving"
            @click="close"
          >
            Agora não
          </button>
          <button
            type="submit"
            class="fin-btn is-main"
            :disabled="!valid || saving"
          >
            {{ saving ? 'Guardando…' : 'Guardar' }}
          </button>
        </footer>
      </form>
    </dialog>
  </Teleport>
</template>

<style src="../RottaPayments/tokens.css"></style>

<style scoped>
.fms {
  width: min(25rem, calc(100vw - 1.5rem));
  max-height: calc(100dvh - 1.5rem);
  margin: auto;
  padding: 0;
  overflow: auto;
  color: var(--f-ink);
  background: var(--f-paper);
  border: 0;
  border-radius: 1.25rem;
  box-shadow:
    0 0 0 1px var(--f-line),
    0 24px 60px rgb(40 25 10 / 0.28);
  animation: fms-in 220ms var(--f-ease);
}

.fms::backdrop {
  background: rgb(30 22 14 / 0.32);
  backdrop-filter: blur(3px);
}

.fms__form {
  display: flex;
  flex-direction: column;
  gap: 1rem;
  padding: 1.25rem;
}

.fms h2 {
  margin: 0;
  color: var(--f-ink);
  font-size: 1.0625rem;
  font-weight: 650;
  letter-spacing: -0.01em;
}

.fms header p {
  margin: 0.15rem 0 0;
  color: var(--f-ink-2);
  font-size: 0.8125rem;
}

.fms__modes {
  display: grid;
  grid-template-columns: repeat(3, 1fr);
  gap: 0.125rem;
  padding: 0.1875rem;
  background: var(--f-field);
  border-radius: 0.75rem;
}

.fms__modes button {
  min-height: 2.125rem;
  padding: 0 0.25rem;
  color: var(--f-ink-2);
  font-size: 0.8125rem;
  font-weight: 550;
  background: transparent;
  border: 0;
  border-radius: 0.5625rem;
  transition: background-color 160ms ease;
}

.fms__modes .is-on {
  color: var(--f-ink);
  background: var(--f-card);
  box-shadow: 0 1px 3px rgb(40 25 10 / 0.16);
}

.fms__day span {
  display: block;
  margin-bottom: 0.35rem;
  color: var(--f-ink-2);
  font-size: 0.75rem;
}

.fms__day input {
  width: 100%;
  height: 2.75rem;
  margin: 0;
  padding: 0 0.75rem;
  color: var(--f-ink);
  font-size: 1rem;
  background: var(--f-card);
  border: 1px solid var(--f-line);
  border-radius: 0.75rem;
}

.dark .fms__day input {
  color-scheme: dark;
}

.fms__months {
  display: grid;
  grid-template-columns: repeat(4, 1fr);
  gap: 0.375rem;
}

.fms__months button {
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  min-height: 2.875rem;
  color: var(--f-ink);
  font-size: 0.875rem;
  font-weight: 600;
  line-height: 1.2;
  background: var(--f-card);
  border: 1px solid var(--f-line);
  border-radius: 0.75rem;
  transition:
    background-color 150ms ease,
    transform 120ms var(--f-ease);
}

.fms__months button:active {
  transform: scale(0.97);
}

.fms__months small {
  color: var(--f-ink-2);
  font-size: 0.6875rem;
  font-weight: 500;
}

.fms__months .is-on {
  color: #fff;
  background: var(--rotta-accent-bottom, #a45730);
  border-color: transparent;
}

.fms__months .is-on small {
  color: rgb(255 255 255 / 0.85);
}

.fms__unknown,
.fms__error {
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.45;
}

.fms__unknown {
  color: var(--f-ink-2);
}

.fms__error {
  padding: 0.6rem 0.75rem;
  color: var(--f-brick);
  background: var(--f-brick-soft);
  border-radius: 0.75rem;
}

.fms__plan {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  min-height: 4.75rem;
  margin: 0;
  padding: 0;
  list-style: none;
}

.fms__plan li {
  display: grid;
  grid-template-columns: 0.5rem 2.75rem minmax(0, 1fr) auto;
  gap: 0.5rem;
  align-items: baseline;
  color: var(--f-ink);
  font-size: 0.8125rem;
}

.fms__plan .is-empty {
  display: block;
  color: var(--f-ink-2);
}

.fms__plan small {
  color: var(--f-ink-2);
  font-size: 0.75rem;
}

.fms__dot {
  align-self: center;
  width: 0.5rem;
  height: 0.5rem;
  background: var(--rotta-accent-bottom, #a45730);
  border-radius: 999px;
}

.is-move .fms__dot {
  background: var(--f-sage);
}

.fms footer {
  display: flex;
  justify-content: flex-end;
  gap: 0.5rem;
}

.fms button:focus-visible,
.fms input:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

@keyframes fms-in {
  from {
    opacity: 0;
    transform: scale(0.97) translateY(6px);
  }
}

@media (pointer: coarse) {
  .fms__modes button,
  .fms footer .fin-btn {
    min-height: 2.75rem;
  }
}

@media (prefers-reduced-motion: reduce) {
  .fms,
  .fms * {
    transition: none;
    animation: none;
  }
}
</style>
