<script setup>
import { computed, onMounted, onUnmounted, ref } from 'vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import FinishChecks from './FinishChecks.vue';
import LabelSwap from './LabelSwap.vue';
import { finishPause } from 'dashboard/helper/rottaFinish';
import { shortPlace } from 'dashboard/helper/rottaRoute';
import '../RottaPayments/tokens.css';
import './calendar.css';

// The last payment came in: the question opens in the middle of the screen,
// once. Closing it leaves the same question in the corner card.
const props = defineProps({
  row: { type: Object, required: true },
  today: { type: String, required: true },
  done: { type: Boolean, default: false },
  busy: { type: Boolean, default: false },
  // Inside a tutorial: no backdrop, no focus and no keys.
  still: { type: Boolean, default: false },
});
const emit = defineEmits(['finish', 'undo', 'later', 'chat', 'close']);

const box = ref(null);
const places = computed(() =>
  [props.row.origin, props.row.destination].map(shortPlace).filter(Boolean)
);
const paidText = computed(() =>
  props.row.finish.parcels === 3
    ? 'O 3º pagamento entrou e está tudo pago.'
    : 'O último pagamento entrou e está tudo pago.'
);
const pause = computed(() => finishPause(props.row, props.today));

const onKey = event => {
  if (event.key === 'Escape' && !props.busy) emit('close');
};
// Whoever is writing to a client goes on writing: the focus is not taken.
const isWriting = () => {
  const field = document.activeElement;
  return (
    field?.isContentEditable || ['INPUT', 'TEXTAREA'].includes(field?.tagName)
  );
};
onMounted(() => {
  if (props.still) return;
  window.addEventListener('keydown', onKey);
  if (!isWriting()) box.value?.focus({ preventScroll: true });
});
onUnmounted(() => window.removeEventListener('keydown', onKey));
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="rotta-fin rotta-cal fpop" :class="{ 'is-still': still }">
    <section
      ref="box"
      class="fpop__box"
      role="dialog"
      aria-label="Este frete já foi concluído?"
      tabindex="-1"
    >
      <button
        type="button"
        class="fpop__close"
        aria-label="Fechar"
        :disabled="busy"
        @click="emit('close')"
      >
        <Icon icon="i-lucide-x" />
      </button>
      <span class="fpop__mark"><Icon icon="i-lucide-badge-check" /></span>
      <h2>{{ done ? 'Frete finalizado' : 'Este frete já foi concluído?' }}</h2>
      <p class="fpop__lead">
        {{
          done
            ? 'O cliente saiu de Clientes fechados.'
            : `${paidText} Posso mudar a etiqueta para Finalizados?`
        }}
      </p>

      <div class="fpop__card">
        <header>
          <Avatar
            :name="row.name"
            :src="row.photo || ''"
            :size="40"
            rounded-full
          />
          <div>
            <b>{{ row.name }}</b>
            <p v-if="places.length">{{ places.join(' para ') }}</p>
          </div>
        </header>
        <FinishChecks v-if="!done" :row="row" :today="today" />
        <LabelSwap :done="done" />
      </div>

      <div class="fpop__buttons">
        <template v-if="done">
          <button
            type="button"
            class="fin-btn"
            :disabled="busy"
            @click="emit('undo')"
          >
            {{ busy ? 'Voltando…' : 'Desfazer' }}
          </button>
          <button
            type="button"
            class="fin-btn is-main"
            :disabled="busy"
            @click="emit('close')"
          >
            Pronto
          </button>
        </template>
        <template v-else>
          <button
            type="button"
            class="fin-btn"
            data-act="later"
            :disabled="busy"
            @click="emit('later')"
          >
            Ainda não
          </button>
          <button
            type="button"
            class="fin-btn is-good"
            data-act="finish"
            :disabled="busy"
            @click="emit('finish')"
          >
            {{ busy ? 'Finalizando…' : 'Sim, finalizar' }}
          </button>
        </template>
      </div>
      <footer v-if="!done">
        <small>{{ `“Ainda não”: pergunto de novo ${pause}.` }}</small>
        <button type="button" class="fin-btn is-plain" @click="emit('chat')">
          Ver a conversa
        </button>
      </footer>
    </section>
  </div>
</template>

<style scoped>
.fpop {
  position: fixed;
  inset: 0;
  z-index: 95;
  display: grid;
  place-items: center;
  padding: 1rem;
  overflow-y: auto;
  background: rgb(20 14 10 / 0.38);
  animation: fpop-in 0.18s ease-out;
}

.fpop.is-still {
  position: static;
  padding: 0;
  background: none;
  animation: none;
}

.fpop__box {
  position: relative;
  display: flex;
  flex-direction: column;
  align-items: center;
  width: min(25rem, 100%);
  padding: 1.5rem 1.25rem 1rem;
  color: var(--f-ink);
  text-align: center;
  background: var(--f-paper);
  border-radius: 1.5rem;
  outline: none;
  box-shadow:
    0 0 0 0.5px rgb(var(--c-ink-rgb) / 0.16),
    0 24px 64px rgb(20 14 10 / 0.34);
}

.fpop .fpop__box:focus,
.fpop .fpop__box:focus-visible {
  outline: none !important;
}

.fpop__close {
  position: absolute;
  top: 0.75rem;
  right: 0.75rem;
  display: grid;
  place-items: center;
  width: 1.875rem;
  height: 1.875rem;
  color: var(--f-ink-2);
  background: var(--f-field);
  border: 0;
  border-radius: 999px;
}

.fpop__mark {
  display: grid;
  place-items: center;
  width: 3rem;
  height: 3rem;
  font-size: 1.5rem;
  color: #fff;
  background: #35805b;
  border-radius: 0.875rem;
}

.fpop h2 {
  margin: 0.75rem 0 0.25rem;
  font-size: 1.1875rem;
  font-weight: 680;
  letter-spacing: -0.01em;
}

.fpop__lead {
  margin: 0;
  font-size: var(--t-sm);
  line-height: 1.45;
  color: var(--f-ink-2);
}

.fpop__card {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
  width: 100%;
  padding: 0.875rem;
  margin: 1rem 0;
  text-align: left;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.fpop__card header {
  display: flex;
  gap: 0.625rem;
  align-items: center;
}

.fpop__card header > div {
  min-width: 0;
}

.fpop__card b {
  overflow-wrap: anywhere;
}

.fpop__card header p {
  margin: 0;
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}

.fpop__buttons {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.5rem;
  width: 100%;
}

.fpop__buttons .fin-btn {
  min-height: 2.75rem;
}

.fpop footer {
  display: flex;
  flex-wrap: wrap;
  gap: 0.25rem 0.75rem;
  align-items: center;
  justify-content: space-between;
  width: 100%;
  margin-top: 0.75rem;
}

.fpop footer small {
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}

@keyframes fpop-in {
  from {
    opacity: 0;
  }
}

@media (prefers-reduced-motion: reduce) {
  .fpop {
    animation: none;
  }
}
</style>
