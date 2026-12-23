<script setup>
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { useCalendarActions } from './actions';
import { KINDS, crewText, helpersText } from 'dashboard/helper/rottaCalendar';
import { hubDayLabel } from 'dashboard/helper/rottaHubTrail';

// Who one place needs, helpers or a fitter, and whether the team already has
// them. `crew` is one entry of crewOf().
const props = defineProps({
  move: { type: Object, required: true },
  kind: { type: String, required: true },
  crew: { type: Object, required: true },
  // In the client's details: the furniture by name and who confirmed.
  full: { type: Boolean, default: false },
});

const { hire, isBusy } = useCalendarActions();
const busy = computed(() =>
  isBusy(`crew-${props.move.id}-${props.crew.role}-${props.crew.place}`)
);
const isFitter = computed(() => props.crew.role === 'fitter');
const signature = computed(() =>
  [props.crew.by, props.crew.at && hubDayLabel(props.crew.at)]
    .filter(Boolean)
    .join(', ')
);
const text = computed(() => {
  const { state, count, place } = props.crew;
  const hired = state === 'hired';
  if (isFitter.value) {
    const fitter = `Montador para ${place === 'origin' ? 'desmontar' : 'montar'}`;
    if (props.full) return fitter;
    return hired ? 'Montador contratado' : `Falta ${crewText(props.crew)}`;
  }
  if (props.full) return helpersText(count);
  if (hired)
    return `${helpersText(count)} ${count === 1 ? 'contratado' : 'contratados'}`;
  return `${count === 1 ? 'Falta' : 'Faltam'} ${helpersText(count)}`;
});
const label = computed(
  () =>
    `Já contratei ${crewText(props.crew)} para a ${KINDS[props.kind].name.toLowerCase()} de ${props.move.name}`
);
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="cal-crew" :class="[`is-${crew.state}`, { 'is-full': full }]">
    <Icon
      :icon="crew.state === 'hired' ? 'i-lucide-circle-check' : crew.icon"
      class="cal-crew__icon"
    />
    <div class="cal-crew__text">
      <b>{{ text }}</b>
      <ul v-if="full && isFitter">
        <li v-for="item in crew.items" :key="item">{{ item }}</li>
      </ul>
      <small v-if="full && crew.state === 'hired'">
        {{ signature ? `Contratado, ${signature}` : 'Contratado' }}
      </small>
    </div>
    <button
      v-if="crew.state === 'pending'"
      type="button"
      class="fin-btn is-good cal-crew__btn"
      :disabled="busy"
      :aria-label="label"
      @click.stop="hire(move, crew, true)"
    >
      {{ busy ? 'Salvando…' : 'Já contratei' }}
    </button>
    <button
      v-else-if="crew.state === 'hired' && full"
      type="button"
      class="fin-btn is-plain cal-crew__btn"
      :disabled="busy"
      @click.stop="hire(move, crew, false)"
    >
      {{ busy ? 'Salvando…' : 'Desfazer' }}
    </button>
  </div>
</template>

<style scoped>
.cal-crew {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  min-height: 2rem;
}

.cal-crew__text {
  flex: 1;
  min-width: 0;
  font-size: var(--t-sm);
  line-height: 1.35;
  color: var(--f-ink);
  overflow-wrap: anywhere;
}

.cal-crew__text b {
  font-weight: 600;
}

.cal-crew__text small {
  display: block;
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}

.cal-crew__text ul {
  padding: 0;
  margin: 0.125rem 0 0;
  list-style: none;
}

.cal-crew__text li {
  position: relative;
  padding-left: 0.75rem;
  color: var(--f-ink-2);
}

.cal-crew__text li::before {
  position: absolute;
  top: 0.5em;
  left: 0.125rem;
  width: 0.25rem;
  height: 0.25rem;
  content: '';
  background: currentcolor;
  border-radius: 999px;
}

.cal-crew__icon {
  flex-shrink: 0;
  width: 1.0625rem;
  height: 1.0625rem;
  color: var(--f-ink-3);
}

.is-pending:not(.is-full) .cal-crew__text,
.is-pending .cal-crew__icon {
  color: var(--f-amber);
}

.is-hired .cal-crew__icon {
  color: var(--f-sage);
}

.cal-crew.is-full {
  align-items: flex-start;
  padding: 0.4375rem 0;
}

.is-full .cal-crew__icon {
  width: 1.25rem;
  height: 1.25rem;
}

.is-full .cal-crew__text {
  font-size: var(--t-md);
}

.is-full .cal-crew__text li {
  font-size: var(--t-sm);
}

.cal-crew__btn.cal-crew__btn {
  flex-shrink: 0;
  min-height: 1.75rem;
  padding: 0.125rem 0.6875rem;
  font-size: var(--t-xs);
}

@media (pointer: coarse) {
  .cal-crew__btn.cal-crew__btn {
    min-height: 2.375rem;
    padding-inline: 0.875rem;
    font-size: var(--t-sm);
  }
}
</style>
