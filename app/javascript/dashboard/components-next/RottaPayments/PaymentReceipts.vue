<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { ref } from 'vue';
import { dayAndTime, formatBRL } from 'dashboard/helper/rottaPayments';

// The receipts that paid a parcel, to open without leaving the Financeiro.
defineProps({ receipts: { type: Array, required: true } });
defineEmits(['open']);

const broken = ref({});
const when = receipt =>
  receipt.paid_on ? dayAndTime(receipt.paid_on) : 'Sem data';
</script>

<template>
  <ul class="fin-receipts">
    <li v-for="receipt in receipts" :key="receipt.id">
      <button
        type="button"
        :aria-label="`Abrir o comprovante${receipt.amount ? ` de ${formatBRL(receipt.amount)}` : ''}`"
        @click="$emit('open', receipt)"
      >
        <span class="fin-receipts__pic" aria-hidden="true">
          <img
            v-if="receipt.thumb && !broken[receipt.id]"
            :src="receipt.thumb"
            alt=""
            loading="lazy"
            @error="broken[receipt.id] = true"
          />
          <span
            v-else
            class="size-4"
            :class="
              receipt.kind === 'pdf' ? 'i-lucide-file-text' : 'i-lucide-receipt'
            "
          />
        </span>
        <span class="fin-receipts__text">
          <strong>
            {{ receipt.scheduled ? 'Agendamento' : 'Comprovante' }}
            <template v-if="receipt.amount">
              de <span>{{ formatBRL(receipt.amount) }}</span>
            </template>
          </strong>
          <small>
            {{ when(receipt) }}, {{ receipt.kind === 'pdf' ? 'PDF' : 'foto' }}
          </small>
        </span>
        <span
          class="i-lucide-maximize-2 fin-receipts__open"
          aria-hidden="true"
        />
      </button>
    </li>
  </ul>
</template>

<style scoped>
.fin-receipts {
  display: grid;
  gap: 0.375rem;
  padding: 0;
  margin: 0.5rem 0 0;
  list-style: none;
}

.fin-receipts button {
  display: flex;
  gap: 0.625rem;
  align-items: center;
  width: 100%;
  max-width: 22rem;
  min-height: 3rem;
  padding: 0.3125rem 0.625rem 0.3125rem 0.3125rem;
  color: var(--f-ink);
  text-align: start;
  background: var(--f-field);
  border-radius: 0.625rem;
  transition: transform 120ms var(--f-ease);
}

.fin-receipts button:active {
  transform: scale(0.98);
}

.fin-receipts button:focus-visible {
  outline: 2px solid var(--f-accent);
  outline-offset: 2px;
}

.fin-receipts__pic {
  display: grid;
  flex: 0 0 auto;
  place-items: center;
  width: 2.375rem;
  height: 2.375rem;
  overflow: hidden;
  color: var(--f-ink-2);
  background: var(--f-card);
  border-radius: 0.4375rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.fin-receipts__pic img {
  width: 100%;
  height: 100%;
  object-fit: cover;
  object-position: top;
}

.fin-receipts__text {
  display: grid;
  flex: 1;
  min-width: 0;
}

.fin-receipts__text strong {
  font-size: 0.8125rem;
  font-weight: 600;
}

.fin-receipts__text strong span {
  white-space: nowrap;
}

.fin-receipts__text small {
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.fin-receipts__open {
  flex: 0 0 auto;
  width: 0.875rem;
  height: 0.875rem;
  color: var(--f-ink-2);
}

@media (prefers-reduced-motion: reduce) {
  .fin-receipts button {
    transition: none;
  }
}
</style>
