<script setup>
import { computed, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import {
  hubDayLabel,
  hubDoc,
  hubTimeLabel,
} from 'dashboard/helper/rottaHubTrail';

// What the contract already brought to this freight: the route, the dates and
// the items the inventory will use. Read from the hub, so it is the same
// whether the contract was sent from the chat or from the hub.
const props = defineProps({
  contract: { type: Object, default: null },
  freight: { type: Object, default: () => ({}) },
  loading: { type: Boolean, default: false },
});
const emit = defineEmits(['retry']);

const { t } = useI18n();
const key = name => `ROTTA_HUB.INVENTORY.CONTRACT.${name}`;

const SERVICE_LABELS = {
  disassembly_origin: 'DISASSEMBLY',
  assembly_destination: 'ASSEMBLY',
  helper_origin: 'HELPERS_ORIGIN',
  helper_destination: 'HELPERS_DESTINATION',
};
const SENT = ['sending', 'sent', 'viewed', 'partial'];

const expanded = ref(false);
watch(
  () => props.freight?.id,
  () => {
    expanded.value = false;
  }
);

const status = computed(() => {
  const doc = hubDoc(props.freight, 'contract');
  if (doc.state === 'signed') {
    const day = hubDayLabel(doc.done_at);
    return {
      tone: 'ok',
      icon: 'i-lucide-badge-check',
      text: day
        ? t(key('SIGNED_AT'), { day, time: hubTimeLabel(doc.done_at) })
        : t(key('SIGNED')),
    };
  }
  if (SENT.includes(doc.state)) {
    return {
      tone: 'wait',
      icon: 'i-lucide-clock-3',
      text: t(key('WAITING')),
    };
  }
  return null;
});

const stops = computed(() =>
  [
    { key: 'origin', label: t(key('ORIGIN')), value: props.contract?.origin },
    {
      key: 'destination',
      label: t(key('DESTINATION')),
      value: props.contract?.destination,
    },
  ].filter(stop => stop.value)
);

const items = computed(() => props.contract?.items || []);
const services = computed(() =>
  (props.contract?.services || [])
    .filter(service => SERVICE_LABELS[service.type])
    .map(service => ({
      key: service.type,
      label: t(key(SERVICE_LABELS[service.type])),
      value: service.items || String(service.quantity),
    }))
);

// One line with what matters at a glance. The trail already in the chat has
// the dates: they show while the hub is read, or when it does not answer.
const facts = computed(() => {
  const pickup = hubDayLabel(
    props.contract?.collection_date || props.freight?.collection_date
  );
  const delivery = hubDayLabel(
    props.contract?.delivery_date || props.freight?.delivery_date
  );
  const time = props.contract?.collection_time;
  const count = items.value.length;
  return [
    pickup && {
      key: 'pickup',
      label: t(key('PICKUP')),
      value: time ? t(key('DAY_TIME'), { day: pickup, time }) : pickup,
    },
    delivery && {
      key: 'delivery',
      label: t(key('DELIVERY')),
      value: delivery,
    },
    count && {
      key: 'items',
      label: t(key('LIST')),
      value: t(key('ITEMS'), { n: count }, count),
    },
    services.value.length && {
      key: 'services',
      label: t(key('SERVICES')),
      value: services.value.map(service => service.label).join(', '),
    },
  ].filter(Boolean);
});
const hasDetails = computed(
  () => items.value.length > 0 || services.value.length > 0
);
const failed = computed(() => !props.loading && !props.contract);
</script>

<template>
  <section
    class="inv-contract"
    :aria-busy="loading"
    aria-labelledby="inv-contract-title"
  >
    <header class="inv-contract-head">
      <h3 id="inv-contract-title" class="inv-contract-title">
        {{ t(key('TITLE')) }}
      </h3>
      <span
        v-if="status"
        class="inv-contract-pill"
        :class="`is-${status.tone}`"
      >
        <span :class="status.icon" class="size-3.5" aria-hidden="true" />
        {{ status.text }}
      </span>
    </header>

    <div class="inv-contract-card">
      <div v-if="stops.length" class="inv-contract-stops">
        <div
          v-for="stop in stops"
          :key="stop.key"
          class="inv-contract-stop"
          :class="`is-${stop.key}`"
        >
          <span class="inv-contract-dot" aria-hidden="true" />
          <dl class="min-w-0">
            <dt>{{ stop.label }}</dt>
            <dd :title="stop.value">{{ stop.value }}</dd>
          </dl>
        </div>
      </div>

      <div v-if="facts.length" class="inv-contract-facts">
        <dl>
          <div v-for="fact in facts" :key="fact.key">
            <dt>{{ fact.label }}</dt>
            <dd>{{ fact.value }}</dd>
          </div>
        </dl>
        <button
          v-if="hasDetails"
          type="button"
          class="inv-contract-action"
          :aria-expanded="expanded"
          aria-controls="inv-contract-details"
          @click="expanded = !expanded"
        >
          {{ expanded ? t(key('LESS')) : t(key('MORE')) }}
          <span
            class="i-lucide-chevron-down inv-contract-chevron size-3.5"
            :class="{ 'is-open': expanded }"
            aria-hidden="true"
          />
        </button>
      </div>

      <p v-if="loading" class="inv-contract-note" role="status">
        <span
          class="i-lucide-loader-circle size-4 shrink-0 motion-safe:animate-spin"
          aria-hidden="true"
        />
        {{ t(key('LOADING')) }}
      </p>
      <div v-else-if="failed" class="inv-contract-note" role="status">
        <span class="i-lucide-cloud-off size-4 shrink-0" aria-hidden="true" />
        <span class="min-w-0 flex-1">{{ t(key('FAILED')) }}</span>
        <button
          type="button"
          class="inv-contract-action"
          @click="emit('retry')"
        >
          {{ t('ROTTA_HUB.INVENTORY.RETRY') }}
        </button>
      </div>
      <p v-else-if="!items.length" class="inv-contract-note is-warn">
        <span
          class="i-lucide-triangle-alert size-4 shrink-0"
          aria-hidden="true"
        />
        {{ t(key('NO_ITEMS')) }}
      </p>

      <div
        v-if="hasDetails && expanded"
        id="inv-contract-details"
        class="inv-contract-details"
      >
        <ul v-if="items.length">
          <li v-for="(item, index) in items" :key="index">
            <span class="inv-contract-qty">{{ item.quantity }}</span>
            <span class="min-w-0">{{ item.name }}</span>
          </li>
        </ul>
        <dl v-if="services.length" class="inv-contract-services">
          <div v-for="service in services" :key="service.key">
            <dt>{{ service.label }}</dt>
            <dd>{{ service.value }}</dd>
          </div>
        </dl>
      </div>
    </div>
  </section>
</template>

<style scoped>
/* Lives inside .inv-panel and uses its palette (light and dark). */
.inv-contract {
  margin: 0 0 22px;
}
.inv-contract-head {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 6px 12px;
  padding: 0 2px 8px;
}
.inv-contract-title {
  margin: 0;
  color: var(--ink-2);
  font-size: 12px;
  font-weight: 600;
}
.inv-contract-pill {
  display: inline-flex;
  align-items: center;
  gap: 5px;
  padding: 3px 10px 3px 7px;
  border-radius: 999px;
  font-size: 12px;
  font-weight: 600;
  line-height: 16px;
  font-variant-numeric: tabular-nums;
}
.inv-contract-pill.is-ok {
  background: var(--sage-soft);
  color: var(--sage);
}
.inv-contract-pill.is-wait {
  background: var(--amber-soft);
  color: var(--amber);
}
.inv-contract-card {
  overflow: hidden;
  border-radius: 18px;
  background: var(--g-card);
  box-shadow:
    inset 0 1px 0 var(--g-edge),
    0 0 0 0.5px var(--g-line);
}
.inv-contract-card > * + * {
  border-top: 0.5px solid var(--g-line);
}
.inv-contract dl {
  margin: 0;
}
.inv-contract dt {
  color: var(--ink-2);
  font-size: 11px;
  line-height: 15px;
}
.inv-contract dd {
  margin: 0;
  color: var(--ink);
  font-size: 13px;
  font-weight: 500;
  line-height: 18px;
  overflow-wrap: anywhere;
}
.inv-contract-stops {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
}
.inv-contract-stop {
  display: flex;
  gap: 9px;
  padding: 11px 14px;
}
.inv-contract-stop + .inv-contract-stop {
  border-left: 0.5px solid var(--g-line);
}
.inv-contract-dot {
  flex-shrink: 0;
  width: 8px;
  height: 8px;
  margin-top: 4px;
  border-radius: 999px;
  background: var(--sage);
}
.is-destination .inv-contract-dot {
  background: var(--brick);
}
.inv-contract-facts {
  display: flex;
  align-items: center;
  gap: 12px;
  padding: 8px 14px;
}
.inv-contract-facts dl {
  display: flex;
  flex: 1;
  flex-wrap: wrap;
  gap: 2px 26px;
  min-width: 0;
}
.inv-contract-facts dl > div {
  display: flex;
  align-items: baseline;
  gap: 7px;
  min-width: 0;
}
.inv-contract-facts dt {
  flex-shrink: 0;
}
.inv-contract-facts dd {
  font-variant-numeric: tabular-nums;
}
.inv-contract-details {
  display: grid;
  gap: 12px;
  padding: 12px 14px 13px;
  animation: inv-contract-in 200ms cubic-bezier(0.23, 1, 0.32, 1);
}
.inv-contract-details ul {
  display: grid;
  gap: 6px;
  margin: 0;
  padding: 0;
  list-style: none;
}
.inv-contract-details li {
  display: flex;
  align-items: baseline;
  gap: 9px;
  font-size: 13px;
  line-height: 18px;
  overflow-wrap: anywhere;
}
.inv-contract-qty {
  flex-shrink: 0;
  min-width: 24px;
  padding: 0 6px;
  border-radius: 7px;
  background: var(--g-hover);
  color: var(--ink-2);
  font-size: 12px;
  font-weight: 600;
  text-align: center;
  font-variant-numeric: tabular-nums;
}
.inv-contract-services {
  display: grid;
  gap: 5px;
}
.inv-contract-details ul + .inv-contract-services {
  padding-top: 11px;
  border-top: 0.5px solid var(--g-line);
}
.inv-contract-services > div {
  display: grid;
  grid-template-columns: 132px minmax(0, 1fr);
  align-items: baseline;
  gap: 9px;
}
.inv-contract-note {
  display: flex;
  align-items: center;
  gap: 9px;
  margin: 0;
  padding: 11px 14px;
  color: var(--ink-2);
  font-size: 12px;
  line-height: 17px;
}
.inv-contract-note.is-warn {
  color: var(--amber);
}
.inv-contract-action {
  display: inline-flex;
  flex-shrink: 0;
  align-items: center;
  gap: 4px;
  height: 24px;
  margin-right: -8px;
  padding: 0 8px;
  border-radius: 999px;
  color: var(--accent);
  font-size: 12px;
  font-weight: 600;
  transition: background-color 120ms ease;
}
.inv-contract-chevron {
  transition: transform 200ms cubic-bezier(0.23, 1, 0.32, 1);
}
.inv-contract-chevron.is-open {
  transform: rotate(180deg);
}
.inv-contract-action:hover {
  background: var(--accent-soft);
}
.inv-contract-action:active {
  background: var(--g-press);
}
.inv-contract-action:focus-visible {
  outline: none;
  box-shadow: 0 0 0 3px var(--focus);
}

@keyframes inv-contract-in {
  from {
    opacity: 0;
    transform: translateY(-4px);
  }
}
@media (prefers-reduced-motion: reduce) {
  .inv-contract-details,
  .inv-contract-chevron {
    animation: none;
    transition: none;
  }
}
@media (max-width: 767px) {
  .inv-contract-facts {
    flex-wrap: wrap;
    gap: 4px 12px;
  }
  .inv-contract-facts dl {
    flex: 1 1 100%;
    gap: 4px 20px;
  }
  .inv-contract-facts .inv-contract-action {
    margin-left: -8px;
  }
  .inv-contract-stops {
    grid-template-columns: minmax(0, 1fr);
  }
  .inv-contract-stop + .inv-contract-stop {
    border-top: 0.5px solid var(--g-line);
    border-left: 0;
  }
  .inv-contract-action {
    height: 32px;
  }
  .inv-contract-services > div {
    grid-template-columns: minmax(0, 1fr);
    gap: 0;
  }
}
</style>
