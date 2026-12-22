<script setup>
import { computed, onBeforeUnmount, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import {
  hubDayLabel,
  hubDoc,
  hubTimeLabel,
} from 'dashboard/helper/rottaHubTrail';
import { inventoryItemIcon, itemHead } from './inventoryItemIcon';

// What the contract already brought to this freight, told by place: what
// happens at the pickup, what happens at the delivery, and the items that
// travel. Read from the hub, so it is the same whether the contract was sent
// from the chat or from the hub.
const props = defineProps({
  contract: { type: Object, default: null },
  freight: { type: Object, default: () => ({}) },
  loading: { type: Boolean, default: false },
});
const emit = defineEmits(['retry']);

const { t, locale } = useI18n();
const key = name => `ROTTA_HUB.INVENTORY.CONTRACT.${name}`;

const STOPS = [
  {
    key: 'origin',
    label: 'PICKUP',
    copy: 'COPY_ORIGIN',
    none: 'NONE_ORIGIN',
    date: 'collection_date',
    helpers: 'helper_origin',
    furniture: {
      type: 'disassembly_origin',
      label: 'DISASSEMBLY',
      icon: 'i-lucide-wrench',
    },
  },
  {
    key: 'destination',
    label: 'DELIVERY',
    copy: 'COPY_DESTINATION',
    none: 'NONE_DESTINATION',
    date: 'delivery_date',
    helpers: 'helper_destination',
    furniture: {
      type: 'assembly_destination',
      label: 'ASSEMBLY',
      icon: 'i-lucide-hammer',
    },
  },
];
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

// "2026-12-23" as the page of a wall calendar: DEZ, 23, Quarta-feira.
const calendarPage = value => {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(value || '')) return null;
  const date = new Date(`${value}T12:00:00`);
  if (Number.isNaN(date.getTime())) return null;
  const language = String(locale?.value || 'pt_BR').replace('_', '-');
  const part = options =>
    date.toLocaleDateString(language, options).replace('.', '');
  const weekday = part({ weekday: 'long' });
  return {
    value,
    month: part({ month: 'short' }),
    day: String(date.getDate()),
    weekday: weekday.charAt(0).toUpperCase() + weekday.slice(1),
    full: part({ day: 'numeric', month: 'long' }),
  };
};

const serviceOf = type =>
  (props.contract?.services || []).find(service => service.type === type);

const stopServices = stop => {
  const helpers = Number(serviceOf(stop.helpers)?.quantity) || 0;
  const furniture = serviceOf(stop.furniture.type);
  const pieces = String(furniture?.items || '')
    .split(/\r?\n|;\s*/)
    .map(piece => piece.replace(/^[•\-*\s]+/, '').trim())
    .filter(Boolean)
    .join(', ');
  return [
    helpers > 0 && {
      key: 'helpers',
      icon: helpers > 1 ? 'i-lucide-users-round' : 'i-lucide-user-round',
      label: t(key('HELPERS'), { n: helpers }, helpers),
    },
    furniture && {
      key: 'furniture',
      icon: stop.furniture.icon,
      label: t(key(stop.furniture.label)),
      // A service without the furniture named is a mistake waiting to happen.
      detail: pieces || t(key('NO_PIECES')),
      warn: !pieces,
    },
  ].filter(Boolean);
};

// The trail already in the chat has the dates: they show while the hub is
// read, or when it does not answer.
const stops = computed(() =>
  STOPS.map(stop => {
    const page = calendarPage(
      props.contract?.[stop.date] || props.freight?.[stop.date]
    );
    const time = stop.key === 'origin' ? props.contract?.collection_time : '';
    let when = t(key('NO_DATE'));
    if (page) {
      when = time
        ? t(key('DAY_TIME'), { day: page.weekday, time })
        : page.weekday;
    }
    return {
      ...stop,
      page,
      when,
      address: props.contract?.[stop.key] || '',
      services: stopServices(stop),
    };
  }).filter(stop => stop.page || stop.address || stop.services.length)
);

const items = computed(() =>
  (props.contract?.items || []).map(item => ({
    ...item,
    icon: inventoryItemIcon(item.name),
  }))
);
const itemsPreview = computed(() =>
  items.value
    .slice(0, 6)
    .map(item => itemHead(item.name))
    .join(', ')
);
const failed = computed(() => !props.loading && !props.contract);

const copied = ref('');
let copiedTimer = null;
const copyAddress = async stop => {
  try {
    await navigator.clipboard.writeText(stop.address);
    copied.value = stop.key;
    clearTimeout(copiedTimer);
    copiedTimer = setTimeout(() => {
      copied.value = '';
    }, 1800);
  } catch (error) {
    useAlert(t(key('COPY_FAILED')));
  }
};
onBeforeUnmount(() => clearTimeout(copiedTimer));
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
        <section
          v-for="stop in stops"
          :key="stop.key"
          class="inv-contract-stop"
          :class="`is-${stop.key}`"
          :aria-label="t(key(stop.label))"
        >
          <div class="inv-contract-when">
            <time
              v-if="stop.page"
              class="inv-contract-page"
              :datetime="stop.page.value"
              :aria-label="stop.page.full"
            >
              <span aria-hidden="true">{{ stop.page.month }}</span>
              <b aria-hidden="true">{{ stop.page.day }}</b>
            </time>
            <span v-else class="inv-contract-page is-empty" aria-hidden="true">
              <span class="i-lucide-calendar-x size-4" />
            </span>
            <p>
              <span>{{ t(key(stop.label)) }}</span>
              <strong>{{ stop.when }}</strong>
            </p>
          </div>

          <div v-if="stop.address" class="inv-contract-address">
            <p>{{ stop.address }}</p>
            <button
              type="button"
              class="inv-contract-copy"
              :class="{ 'is-done': copied === stop.key }"
              :aria-label="t(key(stop.copy))"
              :title="t(key(stop.copy))"
              @click="copyAddress(stop)"
            >
              <span
                class="size-3.5"
                :class="
                  copied === stop.key ? 'i-lucide-check' : 'i-lucide-copy'
                "
                aria-hidden="true"
              />
            </button>
          </div>

          <ul v-if="stop.services.length" class="inv-contract-services">
            <li
              v-for="service in stop.services"
              :key="service.key"
              :class="{ 'is-warn': service.warn }"
            >
              <span class="inv-contract-tile" aria-hidden="true">
                <span :class="service.icon" class="size-4" />
              </span>
              <span class="min-w-0">
                <strong>{{ service.label }}</strong>
                <span v-if="service.detail">{{ service.detail }}</span>
              </span>
            </li>
          </ul>
          <p v-else-if="contract" class="inv-contract-none">
            {{ t(key(stop.none)) }}
          </p>
        </section>
      </div>
      <span class="sr-only" role="status">
        {{ copied ? t(key('COPIED')) : '' }}
      </span>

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

      <template v-if="items.length">
        <button
          type="button"
          class="inv-contract-list"
          :aria-expanded="expanded"
          aria-controls="inv-contract-items"
          @click="expanded = !expanded"
        >
          <span class="inv-contract-tile" aria-hidden="true">
            <span class="i-lucide-package-open size-4" />
          </span>
          <span class="inv-contract-list-text">
            <strong>{{ t(key('ITEMS_TITLE')) }}</strong>
            <span v-if="!expanded">{{ itemsPreview }}</span>
          </span>
          <span class="inv-contract-count">
            {{ t(key('ITEMS'), { n: items.length }, items.length) }}
          </span>
          <span
            class="i-lucide-chevron-down inv-contract-chevron size-4"
            :class="{ 'is-open': expanded }"
            aria-hidden="true"
          />
        </button>
        <ul v-if="expanded" id="inv-contract-items" class="inv-contract-items">
          <li v-for="(item, index) in items" :key="index">
            <span class="inv-contract-tile" aria-hidden="true">
              <span :class="item.icon" class="size-4" />
            </span>
            <span class="inv-contract-item-name">{{ item.name }}</span>
            <span class="inv-contract-qty">{{
              t(key('QUANTITY'), { n: item.quantity })
            }}</span>
          </li>
        </ul>
      </template>
    </div>
  </section>
</template>

<style scoped>
/* Lives inside .inv-panel and uses its palette (light and dark). Pickup is
   green and delivery is red, as on the conversation list and the map. */
.inv-contract {
  container-type: inline-size;
  margin: 0 0 22px;
}
.inv-contract p,
.inv-contract ul {
  margin: 0;
  padding: 0;
  list-style: none;
}
.inv-contract strong {
  color: var(--ink);
  font-weight: 600;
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

/* One block per place */
.inv-contract-stops {
  display: grid;
  grid-auto-columns: minmax(0, 1fr);
  grid-auto-flow: column;
}
.inv-contract-stop {
  --stop: var(--sage);
  --stop-soft: var(--sage-soft);
  display: flex;
  flex-direction: column;
  gap: 10px;
  min-width: 0;
  padding: 14px;
}
.inv-contract-stop.is-destination {
  --stop: var(--brick);
  --stop-soft: var(--brick-soft);
}
.inv-contract-stop + .inv-contract-stop {
  border-left: 0.5px solid var(--g-line);
}
.inv-contract-when {
  display: flex;
  align-items: center;
  gap: 11px;
}
.inv-contract-when p {
  min-width: 0;
}
.inv-contract-when p > span {
  display: block;
  color: var(--stop);
  font-size: 12px;
  font-weight: 600;
  line-height: 16px;
}
.inv-contract-when strong {
  display: block;
  font-size: 15px;
  line-height: 20px;
  font-variant-numeric: tabular-nums;
}
.inv-contract-page {
  display: flex;
  flex-direction: column;
  flex-shrink: 0;
  overflow: hidden;
  width: 42px;
  height: 44px;
  border-radius: 11px;
  background: var(--page, #fff);
  box-shadow:
    0 0 0 0.5px var(--g-line),
    0 2px 5px -2px rgb(0 0 0 / 0.22);
  text-align: center;
}
.inv-contract-page > span {
  background: var(--stop);
  color: var(--page-head, #fff);
  font-size: 10px;
  font-weight: 600;
  line-height: 15px;
}
.inv-contract-page > b {
  color: var(--page-ink, #1f1b16);
  font-size: 20px;
  font-weight: 600;
  line-height: 28px;
  font-variant-numeric: tabular-nums;
}
:global(.dark .inv-contract-page) {
  --page: #35322d;
  --page-ink: #ede9e2;
  --page-head: #1b1a18;
}
.inv-contract-page.is-empty {
  display: grid;
  place-items: center;
  background: var(--g-hover);
  box-shadow: none;
}
.inv-contract-page.is-empty > span {
  background-color: var(--ink-3);
}
.inv-contract-address {
  display: flex;
  align-items: flex-start;
  gap: 6px;
}
.inv-contract-address p {
  flex: 1;
  min-width: 0;
  color: var(--ink);
  font-size: 13px;
  line-height: 18px;
  overflow-wrap: anywhere;
}
.inv-contract-copy {
  position: relative;
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 28px;
  height: 28px;
  margin: -5px -6px 0 0;
  border-radius: 8px;
  color: var(--ink-3);
  transition:
    background-color 120ms ease,
    color 120ms ease,
    transform 120ms ease;
}
/* Finger-sized target without a bigger button */
.inv-contract-copy::after {
  position: absolute;
  inset: -8px;
  content: '';
}
.inv-contract-copy:active {
  background: var(--g-press);
  transform: scale(0.94);
}
.inv-contract-copy.is-done {
  color: var(--sage);
}

/* Services of the place, with the icon tiles of iOS Settings */
.inv-contract-services {
  display: grid;
  gap: 7px;
}
.inv-contract-services li {
  display: flex;
  align-items: center;
  gap: 9px;
  color: var(--ink-2);
  font-size: 13px;
  line-height: 17px;
  overflow-wrap: anywhere;
}
.inv-contract-services strong,
.inv-contract-services strong + span {
  display: block;
}
.inv-contract-tile {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 28px;
  height: 28px;
  border-radius: 8px;
  background: var(--stop-soft, var(--g-hover));
  color: var(--stop, var(--ink-2));
}
.inv-contract-services .is-warn {
  color: var(--amber);
}
.inv-contract-services .is-warn .inv-contract-tile {
  background: var(--amber-soft);
  color: var(--amber);
}
.inv-contract-none {
  color: var(--ink-2);
  font-size: 12px;
  line-height: 17px;
}

/* Items: one row that opens the whole list */
.inv-contract-list {
  display: flex;
  align-items: center;
  gap: 10px;
  width: 100%;
  min-height: 48px;
  padding: 9px 14px;
  border-top: 0.5px solid var(--g-line);
  text-align: left;
  transition: background-color 120ms ease;
}
.inv-contract-list:active {
  background: var(--g-press);
}
.inv-contract-list-text {
  flex: 1;
  min-width: 0;
  color: var(--ink-2);
  font-size: 12px;
  line-height: 16px;
}
.inv-contract-list-text > * {
  display: block;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}
.inv-contract-list-text strong {
  font-size: 13px;
  line-height: 17px;
}
.inv-contract-count {
  flex-shrink: 0;
  color: var(--ink-2);
  font-size: 13px;
  font-variant-numeric: tabular-nums;
}
.inv-contract-chevron {
  flex-shrink: 0;
  color: var(--ink-3);
  transition: transform 200ms cubic-bezier(0.23, 1, 0.32, 1);
}
.inv-contract-chevron.is-open {
  transform: rotate(180deg);
}
.inv-contract .inv-contract-items {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 10px 26px;
  padding: 4px 14px 14px;
  animation: inv-contract-in 200ms cubic-bezier(0.23, 1, 0.32, 1);
}
.inv-contract-items li {
  display: flex;
  align-items: flex-start;
  gap: 10px;
  min-width: 0;
}
.inv-contract-item-name {
  flex: 1;
  min-width: 0;
  padding-top: 5px;
  color: var(--ink);
  font-size: 13px;
  line-height: 18px;
  overflow-wrap: anywhere;
}
.inv-contract-qty {
  flex-shrink: 0;
  padding-top: 5px;
  color: var(--ink);
  font-size: 13px;
  font-weight: 600;
  line-height: 18px;
  font-variant-numeric: tabular-nums;
}

.inv-contract .inv-contract-note {
  display: flex;
  align-items: center;
  gap: 9px;
  padding: 11px 14px;
  border-top: 0.5px solid var(--g-line);
  color: var(--ink-2);
  font-size: 12px;
  line-height: 17px;
}
.inv-contract .inv-contract-note.is-warn {
  color: var(--amber);
}
.inv-contract-action {
  flex-shrink: 0;
  height: 32px;
  margin-right: -8px;
  padding: 0 10px;
  border-radius: 999px;
  color: var(--accent);
  font-size: 12px;
  font-weight: 600;
  transition: background-color 120ms ease;
}
.inv-contract-action:active {
  background: var(--g-press);
}
.inv-contract-copy:focus-visible,
.inv-contract-action:focus-visible {
  outline: none;
  box-shadow: 0 0 0 3px var(--focus);
}
.inv-contract-list:focus-visible {
  outline: none;
  box-shadow: inset 0 0 0 3px var(--focus);
}
@media (hover: hover) and (pointer: fine) {
  .inv-contract-copy:hover {
    background: var(--g-hover);
    color: var(--ink);
  }
  .inv-contract-copy.is-done:hover {
    color: var(--sage);
  }
  .inv-contract-list:hover {
    background: var(--g-hover);
  }
  .inv-contract-action:hover {
    background: var(--accent-soft);
  }
}

@keyframes inv-contract-in {
  from {
    opacity: 0;
    transform: translateY(-4px);
  }
}
@media (prefers-reduced-motion: reduce) {
  .inv-contract .inv-contract-items,
  .inv-contract-chevron,
  .inv-contract-copy {
    animation: none;
    transition: none;
  }
}

/* Follows the width of the window, which can be resized, not the screen */
@container (max-width: 520px) {
  .inv-contract-stops {
    grid-auto-flow: row;
  }
  .inv-contract-stop + .inv-contract-stop {
    border-top: 0.5px solid var(--g-line);
    border-left: 0;
  }
  .inv-contract .inv-contract-items {
    grid-template-columns: minmax(0, 1fr);
  }
}
</style>
