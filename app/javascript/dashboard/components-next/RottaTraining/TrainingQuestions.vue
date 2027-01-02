<script setup>
import { computed, nextTick, ref } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import {
  isRight,
  keepExam,
  savedExam,
  shuffled,
  whyOf,
} from 'dashboard/helper/rottaTraining';

// Questions with the reason of each answer. In the chapters the person tries
// until it is right; in the final one the first answer makes the grade, and what
// was wrong comes back at the end.
const props = defineProps({
  questions: { type: Array, required: true },
  exam: { type: Boolean, default: false },
  seed: { type: Number, default: 1 },
  // Goes on from the same question after a reload.
  keep: { type: Boolean, default: false },
});
const emit = defineEmits(['ready', 'graded', 'miss']);

const queue = ref(
  (props.exam
    ? shuffled(props.questions, props.seed)
    : [...props.questions]
  ).map(question => ({ question, again: false }))
);
const at = ref(0);
const tried = ref([]);
const score = ref(0);
const finished = ref(false);
const root = ref(null);

// ---------- what survives a reload ----------
const results = ref([]);
const redone = ref(0);
const store = () =>
  props.keep &&
  keepExam({ seed: props.seed, results: results.value, redone: redone.value });
const resume = () => {
  const saved = props.keep && savedExam(props.seed);
  if (!saved || saved.results.length > props.questions.length) return;
  results.value = saved.results;
  redone.value = saved.redone || 0;
  score.value = saved.results.filter(Boolean).length;
  const wrong = queue.value.filter(
    (_, index) => saved.results[index] === false
  );
  const first = saved.results.length;
  at.value = first < queue.value.length ? first : first + redone.value;
  queue.value = [
    ...queue.value,
    ...wrong.map(({ question }) => ({ question, again: true })),
  ];
};

const item = computed(() => queue.value[at.value]);
const options = computed(() =>
  shuffled(item.value.question.options, props.seed + at.value * 7 + 3)
);
const last = computed(() => tried.value.at(-1) || null);
const isSolved = computed(() => !!last.value && isRight(last.value));
// In the final one a wrong answer also ends the question: the right one shows.
const isOver = computed(
  () => isSolved.value || (props.exam && !!last.value && !item.value.again)
);
const isLast = computed(() => at.value === queue.value.length - 1);

const choose = option => {
  if (isOver.value || tried.value.includes(option)) return;
  tried.value = [...tried.value, option];
  if (!isRight(option)) emit('miss');
  if (!props.exam) {
    if (isRight(option) && isLast.value) emit('ready');
    return;
  }
  if (!item.value.again) results.value = [...results.value, isRight(option)];
  else if (isRight(option)) redone.value += 1;
  if (!item.value.again && isRight(option)) score.value += 1;
  if (!item.value.again && !isRight(option))
    queue.value = [
      ...queue.value,
      { question: item.value.question, again: true },
    ];
  store();
};
const finish = () => {
  finished.value = true;
  emit('graded', { score: score.value, total: props.questions.length });
  emit('ready');
};
if (props.exam) {
  resume();
  if (at.value >= queue.value.length) {
    at.value = queue.value.length - 1;
    finish();
  }
}
const next = async () => {
  if (isLast.value) {
    finish();
    return;
  }
  at.value += 1;
  tried.value = [];
  await nextTick();
  root.value?.querySelector('h3')?.focus({ preventScroll: true });
  root.value?.scrollIntoView({ block: 'nearest' });
};
const stateOf = option => {
  if (tried.value.includes(option)) return isRight(option) ? 'right' : 'wrong';
  return isOver.value && isRight(option) ? 'right' : '';
};
const grade = computed(() => {
  const part = score.value / props.questions.length;
  if (part === 1) return 'Você acertou tudo de primeira. Parabéns!';
  if (part >= 0.75) return 'Muito bom! Você já conhece o nosso jeito.';
  return 'Você aprendeu com cada erro, e é isso que conta. Dá para rever os capítulos quando quiser.';
});
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div ref="root" class="tq">
    <div v-if="finished" class="tq__grade" role="status">
      <strong>
        {{ score }}<small> de {{ questions.length }}</small>
      </strong>
      <p>{{ grade }}</p>
    </div>
    <template v-else>
      <div
        v-if="queue.length > 1"
        class="tq__count"
        role="img"
        :aria-label="`Pergunta ${at + 1} de ${queue.length}`"
      >
        <i
          v-for="(one, index) in queue"
          :key="index"
          :class="{ 'is-done': index < at, 'is-now': index === at }"
        />
      </div>
      <div v-if="item.question.says" :key="`c${at}`" class="tq__client">
        <span aria-hidden="true">{{ item.question.name[0] }}</span>
        <div>
          <b>{{ item.question.name }}</b>
          <small>{{ item.question.about }}</small>
          <h3 tabindex="-1">{{ item.question.says }}</h3>
        </div>
      </div>
      <template v-else>
        <p v-if="item.again" class="tq__again">
          Esta voltou para você acertar agora.
        </p>
        <h3 :key="`q${at}`" tabindex="-1">{{ item.question.ask }}</h3>
      </template>
      <ul>
        <li v-for="option in options" :key="option[0]">
          <button
            type="button"
            :class="stateOf(option) && `is-${stateOf(option)}`"
            :disabled="isOver || tried.includes(option)"
            @click="choose(option)"
          >
            <span>{{ option[0] }}</span>
            <Icon
              v-if="stateOf(option)"
              :icon="
                stateOf(option) === 'right'
                  ? 'i-lucide-circle-check'
                  : 'i-lucide-circle-x'
              "
            />
          </button>
        </li>
      </ul>
      <div
        class="tq__why"
        :class="last && (isSolved ? 'is-right' : 'is-wrong')"
        role="status"
      >
        <p v-if="last">
          {{ whyOf(last) }}
          <template v-if="!isOver"> Tente outra.</template>
        </p>
        <button
          v-if="isOver && (exam || !isLast)"
          type="button"
          class="fin-btn is-main"
          @click="next"
        >
          {{ exam && isLast ? 'Ver a minha nota' : 'Próxima' }}
        </button>
      </div>
    </template>
  </div>
</template>

<style scoped>
.tq {
  max-width: 40rem;
}

.tq__count {
  display: flex;
  gap: 0.25rem;
  margin-bottom: 1.25rem;
}

.tq__count i {
  flex: 1;
  max-width: 2.5rem;
  height: 0.25rem;
  background: var(--f-line);
  border-radius: 999px;
}

.tq__count .is-done {
  background: var(--f-sage);
}

.tq__count .is-now {
  background: var(--f-accent);
}

.tq h3 {
  margin: 0 0 1rem;
  font-size: 1.1875rem;
  font-weight: 620;
  line-height: 1.4;
  color: var(--f-ink);
  text-wrap: pretty;
  outline: none !important;
}

.tq__again {
  width: fit-content;
  padding: 0.25rem 0.75rem;
  margin: 0 0 0.75rem;
  font-size: 0.875rem;
  color: var(--f-ink);
  background: var(--f-amber-soft);
  border-radius: 999px;
}

.tq__client {
  display: flex;
  gap: 0.75rem;
  margin-bottom: 1.25rem;
  animation: tq-in 300ms var(--f-ease);
}

.tq__client > span {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 2.5rem;
  height: 2.5rem;
  font-weight: 650;
  color: var(--f-accent);
  background: var(--f-accent-soft);
  border-radius: 999px;
}

.tq__client b {
  color: var(--f-ink);
}

.tq__client small {
  display: block;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.tq__client h3 {
  width: fit-content;
  padding: 0.625rem 0.875rem;
  margin: 0.5rem 0 0;
  font-size: 1.0625rem;
  font-weight: 500;
  background: var(--f-card);
  border-radius: 1rem 1rem 1rem 0.25rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.tq ul {
  display: grid;
  gap: 0.5rem;
  padding: 0;
  margin: 0;
  list-style: none;
}

.tq li button {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  justify-content: space-between;
  width: 100%;
  min-height: 3.25rem;
  padding: 0.75rem 1rem;
  font-size: 1rem;
  line-height: 1.4;
  color: var(--f-ink);
  text-align: start;
  background: var(--f-card);
  border: 0;
  border-radius: 0.875rem;
  box-shadow: inset 0 0 0 1px var(--f-line);
  transition:
    background-color 160ms ease,
    transform 120ms var(--f-ease);
}

.tq li button:active:not(:disabled) {
  transform: scale(0.99);
}

.tq li button:disabled {
  opacity: 1;
}

.tq li .is-right {
  background: var(--f-sage-soft);
  box-shadow: inset 0 0 0 1.5px var(--f-sage);
}

.tq li .is-right > :last-child {
  flex-shrink: 0;
  color: var(--f-sage);
}

.tq li .is-wrong {
  background: var(--f-brick-soft);
  box-shadow: none;
}

.tq li .is-wrong > :last-child {
  flex-shrink: 0;
  color: var(--f-brick);
}

.tq__why {
  display: flex;
  flex-wrap: wrap;
  gap: 0.75rem;
  align-items: center;
  justify-content: space-between;
  min-height: 3.5rem;
  padding: 0.875rem 0;
}

.tq__why p {
  flex: 1 1 16rem;
  margin: 0;
  font-size: 1rem;
  line-height: 1.5;
  color: var(--f-ink);
}

.tq__why .fin-btn {
  min-height: 2.75rem;
  padding: 0 1.25rem;
  font-size: 0.9375rem;
}

.tq__grade {
  padding: 2rem 1.5rem;
  text-align: center;
  background: var(--f-card);
  border-radius: 1.25rem;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
}

.tq__grade strong {
  font-size: 3.5rem;
  font-weight: 700;
  line-height: 1;
  letter-spacing: -0.03em;
  color: var(--f-accent);
}

.tq__grade small {
  font-size: 1.25rem;
  font-weight: 500;
  letter-spacing: 0;
  color: var(--f-ink-2);
}

.tq__grade p {
  margin: 1rem auto 0;
  font-size: 1.0625rem;
  color: var(--f-ink);
  text-wrap: balance;
}

@media (hover: hover) {
  .tq li button:hover:not(:disabled) {
    background: var(--f-accent-soft);
  }
}

@keyframes tq-in {
  from {
    opacity: 0;
    transform: translateY(0.5rem);
  }
}

@media (prefers-reduced-motion: reduce) {
  .tq__client {
    animation: none;
  }
}
</style>
