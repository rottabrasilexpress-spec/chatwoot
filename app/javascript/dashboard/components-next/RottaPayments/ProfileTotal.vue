<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onBeforeUnmount, ref, watch } from 'vue';
import {
  currentPaymentFreight,
  formatBRL,
  parseMoney,
  paymentView,
  splitTotal,
} from 'dashboard/helper/rottaPayments';
import { profileFreights } from 'dashboard/helper/rottaHubTrail';
import { usePaymentActions } from 'dashboard/composables/usePaymentActions';
import PaymentSplit from './PaymentSplit.vue';
import { useFarTotal } from './useFarTotal';

// The value typed in the profile is not the total of the Financeiro: asks
// whether it becomes the new one, showing how the open parcels would be.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  amount: { type: String, default: '' },
});
const emit = defineEmits(['restore', 'saved']);

const freight = computed(() =>
  currentPaymentFreight(profileFreights(props.contact))
);
const view = computed(() => paymentView(props.contact, freight.value));
const target = computed(() => ({
  contactId: props.contact?.id || null,
  freightId: freight.value?.id || null,
}));
const { busy, save } = usePaymentActions(target);

// Waits for the person to finish typing the number.
const TYPING_MS = 600;
const typed = ref(props.amount);
let timer = null;
watch(
  () => [props.contact?.id, props.amount],
  ([id, amount], [before]) => {
    clearTimeout(timer);
    if (id !== before) typed.value = amount;
    else
      timer = setTimeout(() => {
        typed.value = amount;
      }, TYPING_MS);
  }
);
onBeforeUnmount(() => clearTimeout(timer));

const total = computed(() => parseMoney(typed.value));
const isOther = computed(
  () =>
    Boolean(view.value?.next) &&
    total.value > 0 &&
    Math.abs(total.value - view.value.total) >= 0.01
);
const split = computed(() =>
  isOther.value ? splitTotal(view.value, total.value) : null
);
const { farText, isAsking, isConfirmed } = useFarTotal(
  computed(() => view.value?.total),
  total
);
const submit = async () => {
  if (!isConfirmed()) return;
  const amount = formatBRL(total.value);
  const saved = await save(
    {
      op: 'total',
      total: total.value,
      from: view.value.total,
      amounts: split.value.amounts,
    },
    'Novo total salvo no perfil, no Financeiro e no hub.'
  );
  if (saved) emit('saved', amount);
};
</script>

<template>
  <section
    v-if="split"
    class="rotta-fin pf-total"
    aria-label="Mudar o valor total da mudança"
  >
    <h5>
      <span class="i-lucide-wallet size-4" aria-hidden="true" />
      Salvar {{ formatBRL(total) }} como novo valor da mudança?
    </h5>
    <p v-if="split.problem" class="pf-total__problem" role="alert">
      {{ split.problem }}
    </p>
    <template v-else>
      <p>
        No Financeiro está {{ formatBRL(view.total) }}.
        {{
          view.received
            ? 'O que já foi pago não muda: a diferença vai para o que falta.'
            : 'A diferença vai para as parcelas.'
        }}
        O contrato assinado continua como está.
      </p>
      <PaymentSplit :view="view" :amounts="split.amounts" />
    </template>
    <p v-if="isAsking" class="fin-far" role="alert">
      <span class="i-lucide-triangle-alert size-4" aria-hidden="true" />
      <span>{{ farText }}</span>
    </p>
    <div class="pf-total__actions">
      <button
        type="button"
        class="fin-btn is-plain"
        :disabled="Boolean(busy)"
        @click="emit('restore', formatBRL(view.total))"
      >
        Voltar para {{ formatBRL(view.total) }}
      </button>
      <button
        v-if="!split.problem"
        type="button"
        class="fin-btn is-main"
        :disabled="Boolean(busy)"
        @click="submit"
      >
        <span
          v-if="busy"
          class="i-lucide-loader-circle size-3.5 motion-safe:animate-spin"
          aria-hidden="true"
        />
        {{
          busy
            ? 'Salvando'
            : isAsking
              ? `Sim, salvar ${formatBRL(total)}`
              : 'Salvar novo valor'
        }}
      </button>
    </div>
  </section>
</template>

<style scoped>
.pf-total {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  padding: 0.875rem;
  color: var(--f-ink);
  background: var(--f-card);
  border: 1px solid var(--f-accent);
  border-radius: 1rem;
}

.pf-total h5 {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  margin: 0;
  font-size: 0.875rem;
  font-weight: 650;
}

.pf-total p {
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.4;
  color: var(--f-ink-2);
}

.pf-total .pf-total__problem {
  font-weight: 600;
  color: var(--f-brick);
}

.pf-total__actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
  justify-content: flex-end;
}

.pf-total .fin-far {
  display: flex;
  gap: 0.5rem;
  align-items: flex-start;
  padding: 0.625rem 0.75rem;
  font-weight: 600;
  color: var(--f-amber);
  background: var(--f-amber-soft);
  border-radius: 0.75rem;
}

.fin-far > span:first-child {
  flex: none;
  margin-top: 0.0625rem;
}
</style>
