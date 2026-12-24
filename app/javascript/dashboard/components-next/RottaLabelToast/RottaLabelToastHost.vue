<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import {
  dismissLabelToast,
  holdLabelToast,
  labelToasts,
  releaseLabelToast,
} from 'dashboard/helper/rottaLabelToast';
import { hubUpdates } from 'dashboard/composables/useRottaHubUpdates';

const HEADINGS = {
  added: 'Etiqueta adicionada',
  removed: 'Etiqueta removida',
  swap: 'Etiquetas atualizadas',
};
const REASONS = {
  draft: 'Contrato em preparo',
  sent: 'Contrato enviado',
  signed: 'Contrato assinado',
  finished: 'Mudança concluída',
  reopened: 'Mudança reaberta',
};
const SIGNS = {
  added: 'i-lucide-plus',
  removed: 'i-lucide-minus',
  swap: 'i-lucide-refresh-cw',
};
const heading = item => HEADINGS[item.action] || HEADINGS.removed;
const sign = item => SIGNS[item.action] || SIGNS.removed;

// The card of the contract sent uses the same corner: both stay readable.
const beside = computed(() => hubUpdates.value.length > 0);
</script>

<template>
  <Teleport to="body">
    <div
      class="rotta-label-toasts"
      :class="{ 'is-beside': beside }"
      aria-live="polite"
      role="status"
    >
      <TransitionGroup name="rotta-label-toast">
        <button
          v-for="item in labelToasts.items"
          :key="item.id"
          type="button"
          class="rotta-label-toast"
          :class="{
            'is-removed': item.action === 'removed',
            'is-swap': item.action === 'swap',
            'is-danger': item.danger,
          }"
          title="Fechar"
          @click="dismissLabelToast(item.id)"
          @pointerenter="holdLabelToast(item.id)"
          @pointerleave="releaseLabelToast(item.id)"
        >
          <span class="rotta-label-toast__badge" aria-hidden="true">
            <span class="i-lucide-tag size-[15px]" />
            <span class="rotta-label-toast__sign">
              <span class="size-[10px]" :class="sign(item)" />
            </span>
          </span>
          <span class="rotta-label-toast__body">
            <span class="rotta-label-toast__head">
              {{ heading(item) }}
              <span class="rotta-label-toast__when">agora</span>
            </span>
            <template v-if="item.action === 'swap'">
              <span class="rotta-label-toast__who">
                <strong class="truncate">{{ item.contactName }}</strong>
                <span>{{ REASONS[item.reason] || REASONS.sent }}</span>
              </span>
              <span class="rotta-label-toast__chips">
                <span
                  v-for="(label, index) in item.removed"
                  :key="`removed-${label.title}`"
                  class="rotta-label-toast__chip is-out"
                  :style="{ '--dot': label.color, '--turn': index }"
                >
                  <span class="rotta-label-toast__dot" aria-hidden="true" />
                  <span class="sr-only">Removida: </span>
                  <span class="truncate">{{ label.title }}</span>
                </span>
                <span
                  v-for="label in item.added"
                  :key="`added-${label.title}`"
                  class="rotta-label-toast__chip is-in"
                  :style="{
                    '--dot': label.color,
                    '--turn': item.removed.length,
                  }"
                >
                  <span
                    class="i-lucide-check size-3 rotta-label-toast__check"
                    aria-hidden="true"
                  />
                  <span class="sr-only">Adicionada: </span>
                  <span class="truncate">{{ label.title }}</span>
                </span>
              </span>
              <span v-if="item.kept.length" class="rotta-label-toast__kept">
                {{ item.kept.map(label => label.title).join(', ') }} continua
              </span>
            </template>
            <span v-else class="rotta-label-toast__label">
              <span
                class="rotta-label-toast__dot"
                :style="{ '--dot': item.color || '#8a8f98' }"
                aria-hidden="true"
              />
              <span class="truncate">{{ item.title }}</span>
            </span>
          </span>
        </button>
      </TransitionGroup>
    </div>
  </Teleport>
</template>

<style scoped>
.rotta-label-toasts {
  position: fixed;
  top: 0.875rem;
  right: 0.875rem;
  z-index: 10000;
  display: flex;
  flex-direction: column;
  align-items: flex-end;
  gap: 0.5rem;
  width: min(21.5rem, calc(100vw - 1.75rem));
  pointer-events: none;
}

.rotta-label-toast {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  width: 100%;
  padding: 0.75rem 0.875rem;
  text-align: start;
  color: rgb(var(--slate-12));
  background: rgb(var(--solid-1) / 0.78);
  border-radius: 1.125rem;
  box-shadow:
    0 0 0 0.5px rgb(var(--slate-12) / 0.14),
    inset 0 0.5px 0 rgb(255 255 255 / 0.55),
    0 10px 30px rgb(0 0 0 / 0.16),
    0 2px 6px rgb(0 0 0 / 0.08);
  backdrop-filter: blur(24px) saturate(180%);
  -webkit-backdrop-filter: blur(24px) saturate(180%);
  pointer-events: auto;
  cursor: default;
}

.rotta-label-toast__badge {
  position: relative;
  display: grid;
  flex: 0 0 auto;
  place-items: center;
  width: 2.25rem;
  height: 2.25rem;
  color: #fff;
  background: linear-gradient(180deg, #3f9b6b, #2f8f5b);
  border-radius: 0.625rem;
  box-shadow: inset 0 0.5px 0 rgb(255 255 255 / 0.35);
}

.rotta-label-toast.is-removed .rotta-label-toast__badge {
  background: linear-gradient(180deg, #8d939c, #737a84);
}

.rotta-label-toast.is-danger .rotta-label-toast__badge {
  background: linear-gradient(180deg, #d0544e, #c2413b);
}

.rotta-label-toast__sign {
  position: absolute;
  right: -0.3rem;
  bottom: -0.3rem;
  display: grid;
  place-items: center;
  width: 1.0625rem;
  height: 1.0625rem;
  color: rgb(var(--slate-12));
  background: rgb(var(--solid-1));
  border-radius: 999px;
  box-shadow:
    0 0 0 0.5px rgb(var(--slate-12) / 0.18),
    0 1px 2px rgb(0 0 0 / 0.12);
}

.rotta-label-toast__body {
  display: flex;
  flex: 1 1 auto;
  flex-direction: column;
  gap: 0.125rem;
  min-width: 0;
}

.rotta-label-toast__head {
  display: flex;
  align-items: baseline;
  justify-content: space-between;
  gap: 0.5rem;
  font-size: 0.8125rem;
  font-weight: 600;
  letter-spacing: -0.005em;
}

.rotta-label-toast__when {
  font-size: 0.6875rem;
  font-weight: 400;
  color: rgb(var(--slate-10));
}

.rotta-label-toast__label {
  display: flex;
  align-items: center;
  gap: 0.375rem;
  min-width: 0;
  font-size: 0.8125rem;
  color: rgb(var(--slate-11));
}

.rotta-label-toast.is-removed .rotta-label-toast__label .truncate {
  text-decoration: line-through;
  text-decoration-color: rgb(var(--slate-12) / 0.35);
}

/* The labels of a contract: the old ones are struck, then the new one lands. */
.rotta-label-toast.is-swap {
  align-items: flex-start;
}

.rotta-label-toasts.is-beside {
  right: calc(min(24rem, 100vw - 2rem) + 1.75rem);
}

@media (max-width: 60rem) {
  .rotta-label-toasts.is-beside {
    top: auto;
    right: 0.875rem;
    bottom: 0.875rem;
  }
}

.rotta-label-toast__who {
  display: flex;
  gap: 0.375rem;
  align-items: baseline;
  min-width: 0;
  font-size: 0.8125rem;
  color: rgb(var(--slate-11));
}

.rotta-label-toast__who strong {
  min-width: 0;
  font-weight: 500;
  color: rgb(var(--slate-12));
}

.rotta-label-toast__who > span {
  flex: 0 0 auto;
  font-size: 0.75rem;
}

.rotta-label-toast__chips {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
  padding-top: 0.375rem;
}

.rotta-label-toast__chip {
  display: inline-flex;
  gap: 0.3125rem;
  align-items: center;
  max-width: 100%;
  padding: 0.1875rem 0.5rem;
  font-size: 0.75rem;
  font-weight: 500;
  color: rgb(var(--slate-12));
  background: rgb(var(--slate-12) / 0.07);
  border-radius: 999px;
}

.rotta-label-toast__chip.is-out {
  color: rgb(var(--slate-11));
  animation: rotta-label-out 260ms calc(420ms + var(--turn) * 110ms) ease-out
    both;
}

.rotta-label-toast__chip.is-out .truncate {
  background: linear-gradient(currentcolor, currentcolor) 0 55% / 100% 1px
    no-repeat;
  animation: rotta-label-strike 260ms calc(420ms + var(--turn) * 110ms)
    cubic-bezier(0.23, 1, 0.32, 1) both;
}

.rotta-label-toast__chip.is-in {
  color: #fff;
  background: #2b8455;
  animation: rotta-label-in 340ms calc(560ms + var(--turn) * 110ms)
    cubic-bezier(0.32, 0.72, 0, 1) both;
}

.rotta-label-toast__check {
  flex: 0 0 auto;
}

.rotta-label-toast__kept {
  padding-top: 0.25rem;
  font-size: 0.75rem;
  color: rgb(var(--slate-11));
}

@keyframes rotta-label-out {
  from {
    opacity: 1;
  }

  to {
    opacity: 0.72;
  }
}

@keyframes rotta-label-strike {
  from {
    background-size: 0 1px;
  }

  to {
    background-size: 100% 1px;
  }
}

@keyframes rotta-label-in {
  from {
    opacity: 0;
    transform: scale(0.92);
  }

  to {
    opacity: 1;
    transform: none;
  }
}

.rotta-label-toast__dot {
  flex: 0 0 auto;
  width: 0.5rem;
  height: 0.5rem;
  background: var(--dot);
  border-radius: 999px;
}

.rotta-label-toast-enter-active {
  transition:
    transform 320ms cubic-bezier(0.32, 0.72, 0, 1),
    opacity 220ms ease-out;
}

.rotta-label-toast-leave-active {
  transition:
    transform 220ms ease-in,
    opacity 180ms ease-in;
}

.rotta-label-toast-move {
  transition: transform 300ms cubic-bezier(0.32, 0.72, 0, 1);
}

.rotta-label-toast-enter-from {
  opacity: 0;
  transform: translateX(1.5rem) scale(0.98);
}

.rotta-label-toast-leave-to {
  opacity: 0;
  transform: translateX(1.5rem);
}

@media (prefers-reduced-motion: reduce) {
  .rotta-label-toast__chip,
  .rotta-label-toast__chip.is-out .truncate {
    animation: none !important;
  }

  .rotta-label-toast-enter-active,
  .rotta-label-toast-leave-active,
  .rotta-label-toast-move {
    transition: opacity 150ms ease;
  }

  .rotta-label-toast-enter-from,
  .rotta-label-toast-leave-to {
    transform: none;
  }
}

@media (prefers-reduced-transparency: reduce) {
  .rotta-label-toast {
    background: rgb(var(--solid-1));
    backdrop-filter: none;
  }
}
</style>
