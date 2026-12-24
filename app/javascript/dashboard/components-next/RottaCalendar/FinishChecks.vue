<script setup>
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { finishChecks } from 'dashboard/helper/rottaFinish';

// Delivered, paid and signed: what makes a move finished, at a glance.
const props = defineProps({
  row: { type: Object, required: true },
  today: { type: String, required: true },
});

const ICONS = {
  ok: 'i-lucide-check',
  warn: 'i-lucide-clock-3',
  ask: 'i-lucide-circle-question-mark',
  todo: 'i-lucide-x',
  quiet: 'i-lucide-minus',
  attention: 'i-lucide-bell-ring',
};
const checks = computed(() => finishChecks(props.row, props.today));
</script>

<template>
  <ul class="cal-checks">
    <li v-for="check in checks" :key="check.key" :class="`is-${check.tone}`">
      <span class="cal-checks__mark">
        <Icon :icon="ICONS[check.key] || ICONS[check.tone]" />
      </span>
      <span class="cal-checks__text">
        <b>{{ check.text }}</b>
        <q v-if="check.quote">{{ check.quote }}</q>
        <small v-if="check.detail">{{ check.detail }}</small>
      </span>
    </li>
  </ul>
</template>

<style scoped>
.cal-checks {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  padding: 0;
  margin: 0;
  list-style: none;
}

.cal-checks li {
  display: flex;
  gap: 0.5rem;
  align-items: flex-start;
}

.cal-checks__mark {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 1.125rem;
  height: 1.125rem;
  margin-top: 0.0625rem;
  font-size: 0.75rem;
  color: var(--f-ink-2);
  background: var(--f-field);
  border-radius: 999px;
}

.is-ok .cal-checks__mark {
  color: #fff;
  background: #35805b;
}

.is-warn .cal-checks__mark,
.is-ask .cal-checks__mark {
  color: color-mix(in srgb, var(--f-amber), var(--f-ink) 15%);
  background: var(--f-amber-soft);
}

.is-todo .cal-checks__mark {
  color: var(--f-brick);
  background: var(--f-brick-soft);
}

.cal-checks__text {
  display: flex;
  flex-direction: column;
  min-width: 0;
  font-size: var(--t-sm);
  line-height: 1.35;
}

.cal-checks__text b {
  font-weight: 550;
  color: var(--f-ink);
}

.is-quiet .cal-checks__text b {
  font-weight: 400;
  color: var(--f-ink-2);
}

.cal-checks__text q {
  display: -webkit-box;
  overflow: hidden;
  color: var(--f-ink-2);
  overflow-wrap: anywhere;
  -webkit-box-orient: vertical;
  -webkit-line-clamp: 2;
}

.cal-checks__text small {
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}
</style>
