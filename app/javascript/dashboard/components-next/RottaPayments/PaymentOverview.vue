<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onMounted, ref } from 'vue';
import Avatar from 'next/avatar/Avatar.vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import PaymentMeter from './PaymentMeter.vue';
import {
  dueText,
  formatBRL,
  groupOverview,
  reviewText,
} from 'dashboard/helper/rottaPayments';
import { canceledView } from 'dashboard/helper/moveCancel';

// Every closed client by what it needs: who paid and who has to be charged.
const props = defineProps({
  // The contacts already open in the dashboard are fresher than the list.
  liveContact: { type: Function, default: () => null },
});
const emit = defineEmits(['open']);

const items = ref([]);
const state = ref('loading');
const search = ref('');

const load = async () => {
  state.value = 'loading';
  try {
    const { data } = await RottaHubAPI.paymentsOverview();
    items.value = data.items || [];
    state.value = 'ready';
  } catch (error) {
    state.value = 'error';
  }
};
onMounted(load);

const plain = value =>
  String(value || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase();
const groups = computed(() => {
  const wanted = plain(search.value);
  const rows = items.value
    .filter(item => plain(item.contact?.name).includes(wanted))
    .map(item => {
      const live = props.liveContact(item.contact.id);
      return live?.custom_attributes?.rotta_hub
        ? {
            ...item,
            contact: {
              ...item.contact,
              custom_attributes: live.custom_attributes,
            },
          }
        : item;
    });
  return groupOverview(rows);
});
const toReceive = computed(() =>
  groups.value.reduce(
    (sum, group) =>
      sum +
      group.rows.reduce((part, row) => part + (row.view?.remaining || 0), 0),
    0
  )
);
// The groups add up only the next instalment of each client. Without a word
// about it, they do not match the total above.
const inNextInstalments = computed(() =>
  groups.value.reduce(
    (sum, group) => sum + (group.key === 'refund' ? 0 : group.amount),
    0
  )
);
const splitNote = computed(() =>
  toReceive.value - inNextInstalments.value >= 0.01
    ? `${formatBRL(inNextInstalments.value)} nas parcelas abaixo. O restante vence depois.`
    : ''
);

const detail = row => {
  if (row.canceled) {
    const canceled = canceledView(row.canceled);
    return canceled ? `${canceled.reason}. ${canceled.money}` : 'Desistiu';
  }
  if (!row.view) return 'Os pagamentos aparecem depois da assinatura.';
  const { next, review } = row.view;
  if (!next) return `Recebido ${formatBRL(row.view.total)}`;
  if (review) return reviewText(review.review);
  return `${next.long}, ${formatBRL(next.remaining)}. ${dueText(next)}`;
};
</script>

<template>
  <div class="fin-all">
    <header class="fin-all__head">
      <p>
        <small>A receber dos clientes fechados</small>
        <strong>{{ state === 'ready' ? formatBRL(toReceive) : '—' }}</strong>
        <small v-if="state === 'ready' && splitNote">{{ splitNote }}</small>
      </p>
      <input
        v-model="search"
        class="fin-input"
        type="search"
        placeholder="Buscar cliente"
        aria-label="Buscar cliente"
      />
    </header>
    <p v-if="state === 'loading'" class="fin-all__empty">
      Buscando os clientes fechados
    </p>
    <p v-else-if="state === 'error'" class="fin-all__empty">
      Não foi possível buscar os clientes agora.
      <button type="button" class="fin-btn is-soft" @click="load">
        Tentar de novo
      </button>
    </p>
    <p v-else-if="!groups.length" class="fin-all__empty">
      {{ search ? 'Nenhum cliente com esse nome.' : 'Nenhum cliente fechado.' }}
    </p>
    <section v-for="group in groups" :key="group.key" class="fin-group">
      <h4 :class="`is-${group.key}`">
        {{ group.title }}
        <span>{{ group.rows.length }}</span>
        <small v-if="group.amount">{{ formatBRL(group.amount) }}</small>
      </h4>
      <ul>
        <li v-for="row in group.rows" :key="row.contact.id">
          <button type="button" class="fin-row" @click="emit('open', row)">
            <Avatar
              :name="row.contact.name"
              :src="row.contact.thumbnail"
              :size="36"
              rounded-full
            />
            <span class="fin-row__text">
              <span class="fin-row__name">{{ row.contact.name }}</span>
              <span class="fin-row__detail">{{ detail(row) }}</span>
            </span>
            <PaymentMeter
              v-if="row.view"
              class="fin-row__meter"
              :view="row.view"
              :labels="false"
            />
            <span
              class="i-lucide-chevron-right size-4 shrink-0 text-[color:var(--f-ink-3)]"
              aria-hidden="true"
            />
          </button>
        </li>
      </ul>
    </section>
  </div>
</template>

<style scoped>
.fin-all {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}

.fin-all__head {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-end;
  justify-content: space-between;
  gap: 0.75rem;
}

.fin-all__head p {
  margin: 0;
}

.fin-all__head small {
  display: block;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.fin-all__head strong {
  font-size: 1.625rem;
  font-weight: 700;
  line-height: 1.15;
  letter-spacing: -0.02em;
}

.fin-all__head .fin-input {
  width: min(100%, 15rem) !important;
}

.fin-all__empty {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.5rem;
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.fin-group h4 {
  display: flex;
  align-items: center;
  gap: 0.375rem;
  padding-inline: 0.25rem;
  margin: 0 0 0.375rem;
  font-size: 0.8125rem;
  font-weight: 650;
}

.fin-group h4 span {
  min-width: 1.25rem;
  padding: 0.05rem 0.375rem;
  font-size: 0.6875rem;
  color: var(--f-ink-2);
  text-align: center;
  background: var(--f-field);
  border-radius: 999px;
}

.fin-group h4 small {
  margin-inline-start: auto;
  font-size: 0.75rem;
  font-weight: 500;
  color: var(--f-ink-2);
}

.fin-group h4.is-review,
.fin-group h4.is-today {
  color: var(--f-amber);
}

.fin-group h4.is-late {
  color: var(--f-brick);
}

.fin-group h4.is-paid {
  color: var(--f-sage);
}

.fin-group ul {
  padding: 0;
  margin: 0;
  overflow: hidden;
  list-style: none;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.fin-row {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  width: 100%;
  padding: 0.5rem 0.75rem;
  text-align: start;
  background: transparent;
  border: 0;
}

.fin-group li + li .fin-row__text {
  box-shadow: 0 -0.5rem 0 -0.4375rem var(--f-line);
}

.fin-row:hover {
  background: var(--f-field);
}

.fin-row__text {
  flex: 1 1 auto;
  min-width: 0;
}

.fin-row__name,
.fin-row__detail {
  display: block;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.fin-row__name {
  font-size: 0.875rem;
  font-weight: 600;
}

.fin-row__detail {
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.fin-row__meter {
  flex: 0 0 7rem;
}

@container (max-width: 30rem) {
  .fin-row__meter {
    display: none;
  }

  .fin-row__detail {
    white-space: normal;
  }

  .fin-all__head .fin-input {
    width: 100% !important;
  }
}
</style>
