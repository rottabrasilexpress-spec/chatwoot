<script setup>
import { computed } from 'vue';
import { calendarLeaf } from 'dashboard/helper/rottaTimeline';

// What the line is about, by shape: a sheet of paper for a document, a coin for
// money, a calendar leaf for a date. The small seal is how it stands now.
const props = defineProps({
  item: { type: Object, required: true },
});

const SHEETS = {
  contract: 'i-lucide-signature',
  inventory: 'i-lucide-list-checks',
  service_order: 'i-lucide-wrench',
  redo: 'i-lucide-rotate-ccw',
};
const DISCS = {
  driver: 'i-ph-steering-wheel-fill',
  move: 'i-lucide-route',
  guard: 'i-lucide-shield-check',
  other: 'i-lucide-info',
};
const SEALS = {
  sent: 'i-lucide-clock',
  viewed: 'i-lucide-eye',
  partial: 'i-lucide-clock',
  signed: 'i-lucide-check',
  happened: 'i-lucide-check',
  paid: 'i-lucide-check',
  refused: 'i-lucide-x',
  expired: 'i-lucide-timer-off',
  failed: 'i-lucide-triangle-alert',
  canceled: 'i-lucide-ban',
  reopened: 'i-lucide-undo-2',
  review: 'i-lucide-search',
  total: 'i-lucide-pencil',
};

const leaf = computed(() => calendarLeaf(props.item.day));
const isDate = computed(() =>
  ['pickup', 'delivery'].includes(props.item.subject)
);
</script>

<template>
  <span class="tl-glyph" :class="`is-${item.tone}`" aria-hidden="true">
    <span v-if="SHEETS[item.subject]" class="tl-sheet">
      <span :class="SHEETS[item.subject]" class="tl-sheet__icon" />
    </span>
    <span v-else-if="item.subject === 'payment'" class="tl-coin">
      {{ 'R$' }}
    </span>
    <span v-else-if="isDate" class="tl-leaf" :class="`is-${item.subject}`">
      <span class="tl-leaf__month">{{ leaf?.month || '' }}</span>
      <span class="tl-leaf__day">{{ leaf?.number || '?' }}</span>
    </span>
    <span v-else class="tl-disc">
      <span :class="DISCS[item.subject] || DISCS.other" class="size-5" />
    </span>
    <span v-if="SEALS[item.state]" class="tl-seal">
      <span :class="SEALS[item.state]" class="size-2.5" />
    </span>
  </span>
</template>

<style scoped>
.tl-glyph {
  --tl-seal: var(--f-ink-3);

  position: relative;
  display: grid;
  flex: 0 0 auto;
  place-items: center;
  width: 2.75rem;
  height: 2.75rem;
}

.tl-glyph.is-done {
  --tl-seal: #35865f;
}

.tl-glyph.is-wait {
  --tl-seal: #a8701a;
}

.tl-glyph.is-stop {
  --tl-seal: #a8483e;
}

/* A sheet with its corner folded */
.tl-sheet {
  position: relative;
  display: grid;
  place-items: center;
  width: 2.125rem;
  height: 2.625rem;
  color: var(--f-accent);
  background: var(--f-accent-soft);
  border-radius: 0.375rem;
  clip-path: polygon(
    0 0,
    calc(100% - 0.625rem) 0,
    100% 0.625rem,
    100% 100%,
    0 100%
  );
}

.tl-sheet::after {
  position: absolute;
  top: 0;
  right: 0;
  width: 0.625rem;
  height: 0.625rem;
  content: '';
  background: currentcolor;
  border-end-start-radius: 0.1875rem;
  opacity: 0.45;
}

.tl-sheet__icon {
  width: 1.25rem;
  height: 1.25rem;
}

.tl-coin {
  display: grid;
  place-items: center;
  width: 2.625rem;
  height: 2.625rem;
  font-size: 0.9375rem;
  font-weight: 700;
  letter-spacing: -0.03em;
  color: #fff;
  background: linear-gradient(180deg, #41946c, #2f7a57);
  border-radius: 999px;
  box-shadow:
    inset 0 0 0 0.1875rem rgb(255 255 255 / 0.2),
    0 1px 2px rgb(20 70 45 / 0.25);
}

.is-wait .tl-coin {
  background: linear-gradient(180deg, #b27a25, #946214);
  box-shadow:
    inset 0 0 0 0.1875rem rgb(255 255 255 / 0.2),
    0 1px 2px rgb(90 60 10 / 0.25);
}

.is-info .tl-coin,
.is-off .tl-coin {
  color: var(--f-sage);
  background: var(--f-sage-soft);
  box-shadow: inset 0 0 0 0.125rem rgb(53 134 95 / 0.3);
}

.tl-leaf {
  display: grid;
  grid-template-rows: 0.9375rem 1fr;
  width: 2.5rem;
  height: 2.625rem;
  overflow: hidden;
  text-align: center;
  background: var(--f-card);
  border-radius: 0.5rem;
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 1px 3px rgb(0 0 0 / 0.14);
}

.tl-leaf__month {
  font-size: 0.6875rem;
  font-weight: 600;
  line-height: 0.9375rem;
  color: #fff;
  background: #37764f;
}

.tl-leaf.is-delivery .tl-leaf__month {
  background: #a5463b;
}

.tl-leaf__day {
  align-self: center;
  font-size: 1.125rem;
  font-weight: 650;
  line-height: 1;
  letter-spacing: -0.02em;
}

.tl-disc {
  display: grid;
  place-items: center;
  width: 2.5rem;
  height: 2.5rem;
  color: var(--f-ink-2);
  background: var(--f-field);
  border-radius: 999px;
}

.tl-seal {
  position: absolute;
  right: -0.1875rem;
  bottom: -0.1875rem;
  display: grid;
  place-items: center;
  width: 1.125rem;
  height: 1.125rem;
  color: #fff;
  background: var(--tl-seal);
  border-radius: 999px;
  box-shadow: 0 0 0 2px var(--tl-back, var(--f-card));
}

/* Beside the day, never over it */
.tl-leaf + .tl-seal {
  right: -0.4375rem;
  bottom: -0.375rem;
}

.is-wait .tl-leaf__day {
  color: var(--f-amber);
}

.is-off .tl-seal,
.is-info .tl-seal {
  color: var(--f-card);
}

.is-off .tl-sheet {
  color: var(--f-ink-3);
  background: var(--f-field);
}
</style>
