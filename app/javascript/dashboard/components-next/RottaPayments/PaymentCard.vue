<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import PaymentMeter from './PaymentMeter.vue';
import {
  currentPaymentFreight,
  dueText,
  formatBRL,
  openPayments,
  paymentView,
  reviewText,
} from 'dashboard/helper/rottaPayments';
import { canceledView, openCancelDialog } from 'dashboard/helper/moveCancel';

// Financeiro at a glance inside the client's profile. The whole card opens
// the window with every option.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  conversationId: { type: [Number, String], default: null },
  schedule: { type: Object, default: null },
});

const freight = computed(() =>
  currentPaymentFreight(props.contact?.custom_attributes?.rotta_hub?.freights)
);
const view = computed(() =>
  paymentView(props.contact, freight.value, new Date(), props.schedule)
);

// Shown only when the client has no other move with payments.
const gaveUp = computed(() =>
  (props.contact?.custom_attributes?.rotta_hub?.freights || []).find(
    canceledView
  )
);
const openCanceled = () =>
  openCancelDialog({
    contact: props.contact,
    conversationId: props.conversationId,
    freightId: gaveUp.value.id,
  });

const status = computed(() => {
  const { next, review } = view.value;
  if (!next) return { tone: 'paid', text: 'Tudo recebido' };
  if (review) return { tone: 'review', text: reviewText(review.review) };
  if (next.received > 0) {
    return {
      tone: next.status,
      text: `${next.long}: faltam ${formatBRL(next.remaining)}`,
    };
  }
  return {
    tone: next.status,
    text: `${next.long} em aberto. ${dueText(next)}`,
  };
});

const open = () =>
  openPayments({
    contactId: props.contact.id,
    conversationId: props.conversationId,
    freightId: freight.value.id,
  });
</script>

<template>
  <button
    v-if="view"
    type="button"
    class="rotta-fin fin-summary"
    aria-label="Abrir o Financeiro do cliente"
    @click="open"
  >
    <span class="fin-summary__top">
      <span class="fin-summary__tile" aria-hidden="true">
        <span class="i-lucide-wallet size-4" />
      </span>
      <span class="fin-summary__name">Financeiro</span>
      <span class="fin-summary__money">
        <strong>{{ formatBRL(view.received) }}</strong>
        de {{ formatBRL(view.total) }}
      </span>
      <span class="fin-summary__go i-lucide-chevron-right" aria-hidden="true" />
    </span>
    <PaymentMeter :view="view" />
    <span class="fin-summary__status" :class="`is-${status.tone}`">
      {{ status.text }}
    </span>
  </button>
  <button
    v-else-if="gaveUp"
    type="button"
    class="rotta-fin fin-summary"
    aria-label="Ver o cancelamento deste frete"
    @click="openCanceled"
  >
    <span class="fin-summary__top">
      <span class="fin-summary__tile" aria-hidden="true">
        <span class="i-lucide-ban size-4" />
      </span>
      <span class="fin-summary__name">Cliente desistiu</span>
      <span class="fin-summary__go i-lucide-chevron-right" aria-hidden="true" />
    </span>
    <span
      class="fin-summary__status"
      :class="canceledView(gaveUp).toRefund ? 'is-review' : 'is-waiting'"
    >
      {{ canceledView(gaveUp).reason }}. {{ canceledView(gaveUp).money }}
    </span>
  </button>
</template>

<style src="./tokens.css"></style>

<style scoped>
.fin-summary {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  width: 100%;
  padding: 0.75rem;
  text-align: start;
  background: var(--f-card);
  border: 0;
  border-radius: 0.875rem;
  box-shadow: 0 0 0 1px var(--f-line);
  transition:
    box-shadow 160ms ease,
    transform 120ms var(--f-ease);
}

.fin-summary:hover {
  box-shadow:
    0 0 0 1px var(--f-line),
    0 4px 14px rgb(60 45 30 / 0.1);
}

.fin-summary:active {
  transform: scale(0.99);
}

.fin-summary__top {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.25rem 0.5rem;
}

.fin-summary__tile {
  display: grid;
  width: 1.625rem;
  height: 1.625rem;
  place-items: center;
  color: #fff;
  background: linear-gradient(180deg, #4aa67c, #2f7a57);
  border-radius: 0.45rem;
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.25);
}

.fin-summary__name {
  font-size: 0.8125rem;
  font-weight: 650;
}

.fin-summary__money {
  margin-inline-start: auto;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.fin-summary__money strong {
  font-size: 0.875rem;
  color: var(--f-ink);
}

.fin-summary__go {
  width: 1rem;
  height: 1rem;
  color: var(--f-ink-3);
}

.fin-summary__status {
  font-size: 0.75rem;
  line-height: 1.35;
  color: var(--f-ink-2);
}

.fin-summary__status.is-paid {
  color: var(--f-sage);
}

.fin-summary__status.is-review,
.fin-summary__status.is-today {
  color: var(--f-amber);
}

.fin-summary__status.is-late {
  color: var(--f-brick);
}
</style>
