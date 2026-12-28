<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onBeforeUnmount, onMounted, reactive, ref } from 'vue';
import {
  MAX_HELPERS,
  applyService,
  pieceProblem,
  pieceText,
  serviceOf,
  servicePieces,
  servicesInWords,
} from 'dashboard/helper/rottaServices';

// Nothing about helpers, disassembly or assembly changes with a single click:
// this says what is there now, what it becomes, and waits for a yes.
const props = defineProps({
  // { kind, key, index, count } of rottaServices.applyService
  ask: { type: Object, required: true },
  values: { type: Object, required: true },
  note: { type: String, default: '' },
});
const emit = defineEmits(['confirm', 'cancel']);

const dialog = ref(null);
const service = computed(() => serviceOf(props.ask.key) || {});
const pieces = computed(() => servicePieces(props.values[props.ask.key]));
const piece = computed(() => pieces.value[props.ask.index] || null);
const current = computed(() => Number(props.values[props.ask.key]) || 0);
const isTyping = computed(() => ['add', 'edit'].includes(props.ask.kind));

const answer = reactive({
  count: props.ask.count ?? 0,
  name: props.ask.kind === 'edit' ? piece.value?.name || '' : '',
  quantity: props.ask.kind === 'edit' ? piece.value?.quantity || 1 : 1,
});

const title = computed(() => {
  const { kind } = props.ask;
  const { label = '', noun = '' } = service.value;
  if (kind === 'count')
    return answer.count
      ? `Mudar ${label.toLowerCase()}?`
      : `Tirar os ${label.toLowerCase()}?`;
  if (kind === 'add') return `Qual móvel entra na ${noun}?`;
  if (kind === 'edit') return `Mudar este móvel da ${noun}?`;
  if (kind === 'remove') return `Tirar da ${noun}?`;
  if (kind === 'none') return `Deixar sem ${noun}?`;
  return 'Tirar todos os serviços?';
});
// What leaves, one per line.
const leaving = computed(() => {
  if (props.ask.kind === 'remove')
    return piece.value ? [pieceText(piece.value)] : [];
  if (props.ask.kind === 'none') return pieces.value.map(pieceText);
  if (props.ask.kind === 'clear') return servicesInWords(props.values);
  return [];
});
const isTaking = computed(
  () =>
    ['remove', 'none', 'clear'].includes(props.ask.kind) ||
    (props.ask.kind === 'count' && answer.count < current.value)
);
const problem = computed(() =>
  isTyping.value
    ? pieceProblem(
        props.values[props.ask.key],
        answer.name,
        props.ask.kind === 'edit' ? props.ask.index : -1
      )
    : ''
);
const problemText = computed(
  () =>
    ({
      repeated: 'Este móvel já está na lista. Mude a quantidade dele.',
      name: 'Escreva o nome do móvel.',
    })[problem.value] || ''
);
const isSame = computed(() => {
  if (props.ask.kind === 'count') return answer.count === current.value;
  return (
    props.ask.kind === 'edit' &&
    answer.name.trim() === piece.value?.name &&
    answer.quantity === piece.value?.quantity
  );
});
const action = computed(() => {
  const { kind } = props.ask;
  if (kind === 'count')
    return answer.count ? `Mudar para ${answer.count}` : 'Sim, tirar ajudantes';
  if (kind === 'add') return 'Colocar na lista';
  if (kind === 'edit') return 'Salvar mudança';
  return 'Sim, tirar';
});
const canConfirm = computed(() => !problem.value && !isSame.value);
const step = (field, by, min, max) => {
  answer[field] = Math.min(Math.max(answer[field] + by, min), max);
};
const confirm = () => {
  if (canConfirm.value)
    emit('confirm', applyService(props.values, props.ask, { ...answer }));
};

let opener = null;
onMounted(() => {
  opener = document.activeElement;
  // The browser keeps it above every window and the focus inside.
  if (dialog.value?.showModal) dialog.value.showModal();
  else dialog.value?.setAttribute('open', '');
});
onBeforeUnmount(() => {
  dialog.value?.close?.();
  opener?.focus?.();
});
</script>

<template>
  <dialog
    ref="dialog"
    class="rotta-fin svc"
    role="alertdialog"
    :aria-label="title"
    @cancel.prevent="emit('cancel')"
    @keydown.esc.stop.prevent="emit('cancel')"
    @input.stop
    @change.stop
    @click.stop
    @pointerdown.stop
    @mousedown.stop
  >
    <div class="svc__body">
      <h4>{{ title }}</h4>

      <div v-if="ask.kind === 'count'" class="svc__count">
        <span>
          <small>Agora</small>
          <strong>{{ current }}</strong>
        </span>
        <span class="i-lucide-arrow-right size-4" aria-hidden="true" />
        <span>
          <small>Fica</small>
          <span class="svc__stepper">
            <button
              type="button"
              aria-label="Diminuir"
              :disabled="!answer.count"
              @click="step('count', -1, 0, MAX_HELPERS)"
            >
              <span class="i-lucide-minus size-4" aria-hidden="true" />
            </button>
            <output aria-live="polite">{{ answer.count }}</output>
            <button
              type="button"
              aria-label="Aumentar"
              :disabled="answer.count >= MAX_HELPERS"
              @click="step('count', 1, 0, MAX_HELPERS)"
            >
              <span class="i-lucide-plus size-4" aria-hidden="true" />
            </button>
          </span>
        </span>
      </div>

      <div v-else-if="isTyping" class="svc__piece">
        <label>
          Móvel
          <input
            v-model="answer.name"
            class="fin-input"
            type="text"
            maxlength="120"
            autofocus
            placeholder="Ex.: guarda-roupa de casal"
            @keydown.enter.prevent="confirm"
          />
        </label>
        <div>
          Quantos
          <span class="svc__stepper">
            <button
              type="button"
              aria-label="Diminuir a quantidade"
              :disabled="answer.quantity <= 1"
              @click="step('quantity', -1, 1, 99)"
            >
              <span class="i-lucide-minus size-4" aria-hidden="true" />
            </button>
            <output aria-live="polite">{{ answer.quantity }}</output>
            <button
              type="button"
              aria-label="Aumentar a quantidade"
              @click="step('quantity', 1, 1, 99)"
            >
              <span class="i-lucide-plus size-4" aria-hidden="true" />
            </button>
          </span>
        </div>
        <p v-if="problemText" class="svc__problem" role="alert">
          {{ problemText }}
        </p>
      </div>

      <ul v-else-if="leaving.length" class="svc__leaving">
        <li v-for="item in leaving" :key="item">
          <span class="i-lucide-minus size-3.5" aria-hidden="true" />
          {{ item }}
        </li>
      </ul>

      <p v-if="note" class="svc__note">{{ note }}</p>
    </div>
    <div class="svc__actions">
      <button type="button" class="fin-btn" @click="emit('cancel')">
        Cancelar
      </button>
      <button
        type="button"
        class="fin-btn"
        :class="isTaking ? 'is-taking' : 'is-main'"
        :disabled="!canConfirm"
        @click="confirm"
      >
        {{ action }}
      </button>
    </div>
  </dialog>
</template>

<style src="../RottaPayments/tokens.css"></style>

<style scoped>
.svc {
  position: fixed;
  inset: 0;
  width: min(23rem, calc(100vw - 2rem));
  max-height: calc(100dvh - 2rem);
  padding: 0;
  margin: auto;
  overflow: auto;
  font-size: 0.875rem;
  background: var(--f-paper);
  border: 0;
  border-radius: 1.25rem;
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 24px 60px rgb(0 0 0 / 0.32);
  animation: svc-in 200ms var(--f-ease);
}

.svc::backdrop {
  background: rgb(20 15 10 / 0.38);
}

@keyframes svc-in {
  from {
    opacity: 0;
    transform: scale(0.96);
  }
}

.svc__body {
  display: grid;
  gap: 0.875rem;
  padding: 1.25rem 1.25rem 1rem;
}

.svc h4 {
  margin: 0;
  font-size: 1.0625rem;
  font-weight: 650;
  line-height: 1.3;
  letter-spacing: -0.01em;
  text-wrap: balance;
}

.svc__count {
  display: flex;
  gap: 1.25rem;
  align-items: flex-end;
  justify-content: center;
  padding: 0.75rem;
  background: var(--f-card);
  border-radius: 0.875rem;
}

.svc__count > span {
  display: grid;
  gap: 0.25rem;
  justify-items: center;
}

.svc__count > span[class^='i-'] {
  margin-bottom: 0.75rem;
  color: var(--f-ink-3);
}

.svc__count small {
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.svc__count strong {
  font-size: 1.25rem;
  line-height: 2.25rem;
}

.svc__stepper {
  display: inline-flex;
  align-items: center;
  background: var(--f-field);
  border-radius: 0.75rem;
}

.svc__stepper button {
  display: grid;
  width: 2.75rem;
  height: 2.25rem;
  padding: 0;
  place-items: center;
  color: var(--f-ink);
  background: transparent;
  border: 0;
  border-radius: 0.75rem;
}

.svc__stepper button:disabled {
  opacity: 0.35;
}

.svc__stepper output {
  min-width: 2rem;
  font-size: 1.125rem;
  font-weight: 650;
  text-align: center;
}

.svc__piece {
  display: grid;
  gap: 0.75rem;
}

.svc__piece label {
  display: grid;
  gap: 0.25rem;
  margin: 0;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-ink-2);
}

.svc__piece > div {
  display: flex;
  align-items: center;
  justify-content: space-between;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.svc__problem {
  margin: 0;
  font-size: 0.75rem;
  color: var(--f-brick);
}

.svc__leaving {
  display: grid;
  gap: 0.5rem;
  padding: 0.75rem 0.875rem;
  margin: 0;
  overflow-wrap: anywhere;
  list-style: none;
  background: var(--f-card);
  border-radius: 0.875rem;
}

.svc__leaving li {
  display: flex;
  gap: 0.5rem;
  line-height: 1.35;
}

.svc__leaving li > span {
  flex: 0 0 auto;
  margin-top: 0.15rem;
  color: var(--f-brick);
}

.svc__note {
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.45;
  color: var(--f-ink-2);
}

.svc__actions {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.5rem;
  padding: 0 1.25rem 1.25rem;
}

.svc .svc__actions .fin-btn {
  min-height: 2.5rem;
}

.svc .fin-btn.is-taking {
  color: #fff;
  background: linear-gradient(180deg, #bb5a50, #a0463d);
}
</style>
