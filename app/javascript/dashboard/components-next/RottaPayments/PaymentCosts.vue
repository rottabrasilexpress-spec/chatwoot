<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import SureButton from './SureButton.vue';
import DriverValueEdit from '../RottaDriverValue/DriverValueEdit.vue';
import {
  formatBRL,
  parseMoney,
  shortDay,
} from 'dashboard/helper/rottaPayments';

// What leaves: driver, helpers, assembly. Internal, the client never sees it.
const props = defineProps({
  view: { type: Object, required: true },
  finance: { type: Object, default: null },
  error: { type: String, default: '' },
  busy: { type: String, default: '' },
  driverValue: { type: String, default: '' },
  contact: { type: Object, default: () => ({}) },
  freightId: { type: String, default: '' },
});
const emit = defineEmits(['save', 'retry', 'driverValue']);

const costs = computed(() => props.finance?.costs || []);
const hubDriver = computed(() =>
  costs.value.filter(cost => String(cost.type).startsWith('driver_'))
);
// Without costs in the hub, the driver's value typed in the profile counts.
const profileDriver = computed(() =>
  hubDriver.value.length ? 0 : parseMoney(props.driverValue) || 0
);
// A part already paid to him: the value is no longer changed from here.
const driverPaid = computed(() => hubDriver.value.some(cost => cost.paid));
const total = computed(
  () => (props.finance?.costs_total || 0) + profileDriver.value
);
const net = computed(() => props.view.total - total.value);
const percent = computed(() =>
  props.view.total ? Math.round((net.value / props.view.total) * 100) : 0
);
</script>

<template>
  <section class="fin-card" aria-labelledby="fin-costs-title">
    <header class="fin-costs__head">
      <h4 id="fin-costs-title" class="fin-card__title">Motorista e equipe</h4>
      <small>
        <span class="i-lucide-lock size-3" aria-hidden="true" />
        Só a equipe vê
      </small>
    </header>
    <p v-if="error" class="fin-costs__empty">
      {{ error }}
      <button type="button" class="fin-btn is-soft" @click="emit('retry')">
        Tentar de novo
      </button>
    </p>
    <p v-else-if="!finance" class="fin-costs__empty">Buscando no hub</p>
    <template v-else>
      <div v-if="!driverPaid" class="fin-costs__driver">
        <span>Valor combinado com o motorista</span>
        <DriverValueEdit
          :contact="contact"
          :freight-id="freightId"
          @saved="emit('driverValue')"
        />
      </div>
      <ul class="fin-costs">
        <li v-for="cost in costs" :key="cost.type">
          <span class="fin-costs__name">
            {{ cost.label }}
            <small v-if="cost.paid" class="is-good">
              Pago{{ cost.paid_at ? ` em ${shortDay(cost.paid_at)}` : '' }}
            </small>
          </span>
          <strong>{{ formatBRL(cost.amount) }}</strong>
          <SureButton
            :label="cost.paid ? 'Desfazer' : 'Marcar pago'"
            :disabled="Boolean(busy)"
            @confirm="
              emit(
                'save',
                { op: 'cost', cost: cost.type, paid: !cost.paid },
                cost.paid ? 'Voltou para pendente.' : 'Marcado como pago.'
              )
            "
          />
        </li>
        <li v-if="profileDriver">
          <span class="fin-costs__name">
            Motorista
            <small>Chegando ao hub</small>
          </span>
          <strong>{{ formatBRL(profileDriver) }}</strong>
        </li>
      </ul>
      <p v-if="!costs.length && !profileDriver" class="fin-costs__empty">
        O valor do motorista ainda não foi preenchido no frete.
      </p>
      <p v-else class="fin-costs__net" :class="{ 'is-negative': net < 0 }">
        <span>Fica para a Rotta</span>
        <strong>{{ formatBRL(net) }}</strong>
        <small>{{ percent }}%</small>
      </p>
    </template>
  </section>
</template>

<style scoped>
.fin-costs__driver {
  display: flex;
  flex-wrap: wrap;
  gap: 0.25rem 0.75rem;
  align-items: center;
  justify-content: space-between;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.fin-costs__driver :deep(.dv__value) {
  font-weight: 600;
  color: var(--f-ink);
}

.fin-costs__head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
}

.fin-costs__head small {
  display: inline-flex;
  align-items: center;
  gap: 0.25rem;
  font-size: 0.6875rem;
  color: var(--f-ink-3);
}

.fin-costs {
  padding: 0;
  margin: 0.375rem 0 0;
  list-style: none;
}

.fin-costs li {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  min-height: 2.75rem;
  font-size: 0.8125rem;
  border-bottom: 1px solid var(--f-line);
}

.fin-costs__name {
  flex: 1 1 auto;
  min-width: 0;
}

.fin-costs__name small {
  display: block;
  font-size: 0.6875rem;
  color: var(--f-ink-3);
}

.fin-costs__name small.is-good {
  font-weight: 600;
  color: var(--f-sage);
}

.fin-costs strong {
  font-weight: 600;
  white-space: nowrap;
}

.fin-costs__empty {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
  margin: 0.5rem 0 0;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.fin-costs__net {
  display: flex;
  align-items: baseline;
  gap: 0.5rem;
  margin: 0.75rem 0 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.fin-costs__net strong {
  margin-inline-start: auto;
  font-size: 1rem;
  font-weight: 650;
  color: var(--f-sage);
}

.fin-costs__net.is-negative strong {
  color: var(--f-brick);
}
</style>
