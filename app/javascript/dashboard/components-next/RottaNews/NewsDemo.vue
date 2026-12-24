<script setup>
import {
  computed,
  nextTick,
  onBeforeUnmount,
  onMounted,
  ref,
  watch,
} from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import FinishNotice from '../RottaCalendar/FinishNotice.vue';
import SignatureNotice from '../RottaCalendar/SignatureNotice.vue';
import QuoteTimeline from '../RottaQuotes/QuoteTimeline.vue';
import FutureMoveCard from '../RottaFuture/FutureMoveCard.vue';
import { signKey } from 'dashboard/composables/useRottaCalendarAlerts';
import '../RottaCalendar/calendar.css';
import '../RottaCalendar/notices.css';

// The real notice (or card), with an invented client, inside the step that explains it:
// the thing to look at is lit and the rest is dimmed. Nothing here can be
// clicked, so nobody sends anything while learning.
const props = defineProps({
  scene: { type: String, required: true },
  focus: { type: String, default: '' },
});

const dayFrom = days => new Date(Date.now() + days * 86400000);
const iso = days => dayFrom(days).toISOString();
const today = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'America/Sao_Paulo',
}).format(new Date());

const waiting = {
  id: 1,
  name: 'Ana Exemplo',
  doc: 'contract',
  level: 'waiting',
  over: false,
  can_remind: true,
  sent_at: iso(-1),
  deadline_at: iso(3),
};
const expired = {
  id: 2,
  name: 'Bruno Exemplo',
  doc: 'inventory',
  level: 'expired',
  over: false,
  driver_signed: true,
  can_remind: false,
  sent_at: iso(-6),
  deadline_at: iso(-3),
};
const finished = {
  id: 3,
  name: 'Carla Exemplo',
  origin: 'São Paulo - SP',
  destination: 'Curitiba - PR',
  proof: { quote: 'Já descarregamos tudo', said_by: 'equipe' },
  signing: [],
  finish: {
    ready: true,
    delivered: true,
    delivery_on: today,
    paid: true,
    total: 4000,
    remaining: 0,
    parcels: 3,
    paid_parcels: 3,
    contract: 'signed',
    inventory: 'signed',
  },
};
const checks = { [signKey(expired)]: { deadline_at: iso(3), people: [] } };
const row = computed(() => (props.scene === 'expired' ? expired : waiting));
const progress = computed(() =>
  props.scene === 'sent' ? { [signKey(waiting)]: { step: 'done' } } : {}
);

const items = [
  { quantity: 1, name: 'Geladeira' },
  { quantity: 1, name: 'Sofá' },
  { quantity: 12, name: 'Caixas' },
];
const quotes = [
  {
    code: 'B',
    at: iso(-1),
    value: 5980,
    transport_only: 5380,
    cubage: 19.8,
    items,
    services: [],
    kind: 'material',
    previous_code: 'A',
    changes: ['➕ Incluiu: Máquina de lavar', '🔄 Caixas: 10 → 12'],
    message_id: 2,
    conversation_id: 1,
  },
  {
    code: 'A',
    at: iso(-5),
    value: 5600,
    transport_only: 5000,
    cubage: 18.6,
    items: items.slice(0, 2),
    services: [],
    changes: [],
    message_id: 1,
    conversation_id: 1,
  },
];

const inMonths = iso(110).slice(0, 7);
const future = {
  conversation_id: 1,
  customer_name: 'Davi Exemplo',
  date: `${inMonths}-01`,
  precision: 'month',
  said: 'só daqui uns meses, quando acabar a escola',
  source: 'client',
  status: 'active',
  next_kind: 'touch',
  next_at: new Date(
    Date.parse(`${inMonths}-01T13:00:00Z`) - 45 * 86400000
  ).toISOString(),
  touch: 0,
};

const stage = ref(null);
const light = ref(null);
const aim = async () => {
  await nextTick();
  const box = stage.value;
  const target = props.focus && box?.querySelector(props.focus);
  if (!target) {
    light.value = null;
    return;
  }
  const outer = box.getBoundingClientRect();
  const inner = target.getBoundingClientRect();
  const top = inner.top - outer.top + box.scrollTop;
  box.scrollTop = Math.max(0, top - (box.clientHeight - inner.height) / 2);
  light.value = {
    // The hand must not cover the words of a small button.
    small: inner.width < 180,
    top: `${top - 4}px`,
    left: `${inner.left - outer.left - 4}px`,
    width: `${inner.width + 8}px`,
    height: `${inner.height + 8}px`,
  };
};
// The letters may arrive after the card and move everything.
const watcher = new ResizeObserver(aim);
onMounted(() => {
  aim();
  if (stage.value.firstElementChild)
    watcher.observe(stage.value.firstElementChild);
  document.fonts?.ready.then(() => stage.value && aim());
});
onBeforeUnmount(() => watcher.disconnect());
watch(() => [props.scene, props.focus], aim);
</script>

<template>
  <div
    ref="stage"
    class="news-demo rotta-cal cal-notices"
    inert
    aria-hidden="true"
  >
    <FinishNotice
      v-if="scene === 'finish'"
      :rows="[finished]"
      :done="{}"
      :busy="{}"
      :today="today"
      open
    />
    <QuoteTimeline
      v-else-if="scene === 'quotes' || scene === 'contract'"
      :key="scene"
      :sample="quotes"
      :amount="scene === 'contract' ? 'R$ 5.000,00' : 'R$ 5.980,00'"
      :contract="scene === 'contract' ? 5000 : null"
    />
    <FutureMoveCard
      v-else-if="scene === 'future'"
      :conversation-id="1"
      :sample="future"
    />
    <SignatureNotice
      v-else
      :key="scene"
      :rows="[row]"
      :busy="{}"
      :progress="progress"
      :checks="checks"
      :today="today"
      open
    />
    <span
      v-if="light"
      class="news-demo__light"
      :class="{ 'is-small': light.small }"
      :style="{
        top: light.top,
        left: light.left,
        width: light.width,
        height: light.height,
      }"
    >
      <span><Icon icon="i-lucide-mouse-pointer-click" /></span>
    </span>
  </div>
</template>

<style scoped>
.news-demo.news-demo {
  position: relative;
  display: block;
  max-height: min(17rem, 36dvh);
  padding: 0.75rem;
  margin: 0.75rem 0 0;
  overflow: hidden;
  background: var(--f-field);
  border-radius: 1.125rem;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
}

.news-demo :deep(.cal-notice) {
  backdrop-filter: none;
}

.news-demo :deep(.cal-notice__list) {
  max-height: none;
}

.news-demo__light {
  position: absolute;
  border-radius: 1.0625rem;
  box-shadow:
    0 0 0 2.5px var(--rotta-accent-top, #ba6b42),
    0 0 0 60rem rgb(24 16 10 / 0.4);
}

.news-demo__light > span {
  position: absolute;
  right: -0.25rem;
  bottom: -0.625rem;
  display: grid;
  place-items: center;
  width: 2rem;
  height: 2rem;
  font-size: 1.125rem;
  color: #fff;
  background: var(--rotta-accent-bottom, #a45730);
  border-radius: 999px;
  box-shadow: 0 4px 12px rgb(0 0 0 / 0.3);
  animation: news-press 1100ms ease-in-out infinite alternate;
}

.news-demo__light.is-small > span {
  right: -1.75rem;
}

@keyframes news-press {
  to {
    transform: scale(0.86);
  }
}

@media (prefers-reduced-motion: reduce) {
  .news-demo__light > span {
    animation: none;
  }
}
</style>
