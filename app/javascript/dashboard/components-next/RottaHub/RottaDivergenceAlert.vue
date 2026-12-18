<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { nextTick, ref } from 'vue';

// 18/12 (Kelvin): alerta grande, no estilo do macOS, quando o que o atendente
// vai enviar contradiz algo já dito na conversa. "Corrigir mensagem" é o
// padrão (Enter / Esc); enviar mesmo assim é uma escolha consciente.
defineProps({
  checking: { type: Boolean, default: false },
});

const items = ref([]);
const visible = ref(false);
const fixButton = ref(null);
let resolver = null;

const open = list => {
  items.value = Array.isArray(list) ? list : [];
  visible.value = true;
  nextTick(() => fixButton.value?.focus());
  return new Promise(resolve => {
    resolver = resolve;
  });
};

const close = choice => {
  visible.value = false;
  const resolve = resolver;
  resolver = null;
  resolve?.(choice);
};

const TOPIC_ICON = {
  Data: 'i-lucide-calendar-x',
  Endereço: 'i-lucide-map-pin-off',
  Valor: 'i-lucide-badge-dollar-sign',
  Serviço: 'i-lucide-wrench',
  Itens: 'i-lucide-package',
  Outro: 'i-lucide-message-circle-warning',
};

const when = value => {
  const date = new Date(value);
  if (Number.isNaN(date.getTime())) return '';
  return new Intl.DateTimeFormat('pt-BR', {
    timeZone: 'America/Sao_Paulo',
    day: '2-digit',
    month: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
  }).format(date);
};

defineExpose({ open });
</script>

<template>
  <Teleport to="body">
    <Transition name="rotta-div-pill">
      <div v-if="checking" class="rotta-div-pill" role="status">
        <span class="rotta-div-pill__spin" aria-hidden="true" />
        Conferindo com a conversa…
      </div>
    </Transition>
    <Transition name="rotta-div">
      <div v-if="visible" class="rotta-div-backdrop">
        <section
          class="rotta-div"
          role="alertdialog"
          aria-modal="true"
          aria-labelledby="rotta-div-title"
          @keydown.esc.prevent="close('edit')"
        >
          <div class="rotta-div__badge" aria-hidden="true">
            <span class="i-lucide-triangle-alert" />
          </div>
          <h2 id="rotta-div-title">Isso contradiz a conversa</h2>
          <p class="rotta-div__lead">
            A mensagem ainda não foi enviada. Confira antes de mandar ao
            cliente.
          </p>
          <ul class="rotta-div__list">
            <li v-for="(item, index) in items" :key="index">
              <span class="rotta-div__topic">
                <span
                  :class="TOPIC_ICON[item.topic] || TOPIC_ICON.Outro"
                  aria-hidden="true"
                />
                {{ item.topic }}
              </span>
              <p v-if="item.why" class="rotta-div__why">{{ item.why }}</p>
              <div class="rotta-div__quote is-draft">
                <small>Você vai enviar</small>
                <span>“{{ item.draft }}”</span>
              </div>
              <div class="rotta-div__quote is-said">
                <small>
                  {{
                    item.said_by === 'cliente'
                      ? 'O cliente disse'
                      : 'A equipe disse'
                  }}
                  <span v-if="when(item.said_at)">
                    em {{ when(item.said_at) }}
                  </span>
                </small>
                <span>“{{ item.said }}”</span>
              </div>
            </li>
          </ul>
          <div class="rotta-div__actions">
            <button
              type="button"
              class="rotta-div__send"
              @click="close('send')"
            >
              Enviar mesmo assim
            </button>
            <button
              ref="fixButton"
              type="button"
              class="rotta-div__fix"
              @click="close('edit')"
            >
              Corrigir mensagem
            </button>
          </div>
        </section>
      </div>
    </Transition>
  </Teleport>
</template>

<style scoped>
.rotta-div-backdrop {
  position: fixed;
  inset: 0;
  z-index: 80;
  display: grid;
  place-items: center;
  padding: 1rem;
  background: rgb(20 16 12 / 0.32);
  backdrop-filter: blur(6px) saturate(120%);
}

.rotta-div {
  display: flex;
  flex-direction: column;
  align-items: center;
  width: min(30rem, 100%);
  max-height: calc(100vh - 2rem);
  padding: 1.5rem 1.25rem 1.1rem;
  overflow: auto;
  @apply bg-n-solid-1 text-n-slate-12;
  border-radius: 1.25rem;
  box-shadow:
    0 0 0 1px rgb(var(--slate-12) / 0.1),
    0 30px 80px rgb(0 0 0 / 0.3);
  text-align: center;
}

.rotta-div__badge {
  display: grid;
  width: 3.25rem;
  height: 3.25rem;
  margin-bottom: 0.6rem;
  place-items: center;
  color: #fff;
  background: linear-gradient(160deg, #e8a33d, #c7771a);
  border-radius: 0.9rem;
  box-shadow: 0 6px 16px rgb(199 119 26 / 0.35);
  font-size: 1.6rem;
}

.rotta-div h2 {
  margin: 0;
  font-size: 1.0625rem;
  font-weight: 700;
  letter-spacing: -0.01em;
}

.rotta-div__lead {
  margin: 0.3rem 0 0.9rem;
  @apply text-n-slate-11;
  font-size: 0.8125rem;
}

.rotta-div__list {
  display: flex;
  flex-direction: column;
  gap: 0.6rem;
  width: 100%;
  margin: 0;
  padding: 0;
  list-style: none;
  text-align: left;
}

.rotta-div__list li {
  display: flex;
  flex-direction: column;
  gap: 0.4rem;
  padding: 0.75rem;
  @apply bg-n-alpha-1;
  border-radius: 0.85rem;
}

.rotta-div__topic {
  display: inline-flex;
  align-items: center;
  align-self: flex-start;
  gap: 0.3rem;
  padding: 0.15rem 0.55rem;
  color: #9a5a12;
  background: rgb(232 163 61 / 0.18);
  border-radius: 999px;
  font-size: 0.72rem;
  font-weight: 700;
}

.rotta-div__why {
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 600;
  line-height: 1.35;
}

.rotta-div__quote {
  display: flex;
  flex-direction: column;
  gap: 0.1rem;
  padding: 0.45rem 0.6rem;
  border-radius: 0.6rem;
  font-size: 0.8125rem;
  line-height: 1.4;
}

.rotta-div__quote small {
  font-size: 0.6875rem;
  font-weight: 600;
}

.rotta-div__quote.is-draft {
  background: rgb(200 69 59 / 0.09);
  box-shadow: inset 3px 0 0 #c8453b;
}

.rotta-div__quote.is-draft small {
  color: #b23b32;
}

.rotta-div__quote.is-said {
  background: rgb(63 143 90 / 0.1);
  box-shadow: inset 3px 0 0 #3f8f5a;
}

.rotta-div__quote.is-said small {
  color: #2f7448;
}

.rotta-div__actions {
  display: flex;
  gap: 0.5rem;
  width: 100%;
  margin-top: 1rem;
}

.rotta-div__actions button {
  flex: 1;
  height: 2.5rem;
  border: 0;
  border-radius: 0.7rem;
  font-size: 0.8125rem;
  font-weight: 600;
  cursor: pointer;
  transition: transform 0.1s ease;
}

.rotta-div__actions button:active {
  transform: scale(0.98);
}

.rotta-div__send {
  @apply text-n-slate-12 bg-n-alpha-2;
}

.rotta-div__fix {
  color: #fff;
  background: rgb(var(--brand));
}

.rotta-div__actions button:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

.rotta-div-pill {
  position: fixed;
  bottom: 6.5rem;
  left: 50%;
  z-index: 75;
  display: inline-flex;
  align-items: center;
  gap: 0.5rem;
  padding: 0.45rem 0.9rem;
  @apply text-n-slate-12 bg-n-solid-1;
  border-radius: 999px;
  box-shadow:
    0 0 0 1px rgb(var(--slate-12) / 0.1),
    0 10px 26px rgb(0 0 0 / 0.18);
  font-size: 0.78rem;
  font-weight: 600;
  transform: translateX(-50%);
}

.rotta-div-pill__spin {
  width: 0.85rem;
  height: 0.85rem;
  border: 2px solid rgb(var(--slate-12) / 0.15);
  border-top-color: rgb(var(--brand));
  border-radius: 999px;
  animation: rotta-div-spin 0.7s linear infinite;
}

@keyframes rotta-div-spin {
  to {
    transform: rotate(360deg);
  }
}

.rotta-div-enter-active,
.rotta-div-leave-active {
  transition: opacity 180ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rotta-div-enter-active .rotta-div {
  transition: transform 220ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rotta-div-enter-from,
.rotta-div-leave-to {
  opacity: 0;
}

.rotta-div-enter-from .rotta-div {
  transform: scale(0.95);
}

.rotta-div-pill-enter-active,
.rotta-div-pill-leave-active {
  transition: opacity 150ms ease;
}

.rotta-div-pill-enter-from,
.rotta-div-pill-leave-to {
  opacity: 0;
}

:global(.dark .rotta-div__topic) {
  color: #f0c27a;
}

:global(.dark .rotta-div__quote.is-draft small) {
  color: #f0948c;
}

:global(.dark .rotta-div__quote.is-said small) {
  color: #8fd1a6;
}

@media (prefers-reduced-motion: reduce) {
  .rotta-div-enter-active .rotta-div {
    transition: none;
  }

  .rotta-div-pill__spin {
    animation-duration: 2s;
  }
}
</style>
