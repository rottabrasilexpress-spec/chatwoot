<script setup>
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { useCalendarActions } from './actions';
import { KINDS, crewState, helpersText } from 'dashboard/helper/rottaCalendar';
import { hubDayLabel } from 'dashboard/helper/rottaHubTrail';

// The helpers of one place: how many, and whether the team already has them.
const props = defineProps({
  move: { type: Object, required: true },
  kind: { type: String, required: true },
  // In the client's details: says who confirmed and shows the empty places.
  full: { type: Boolean, default: false },
});

const { today, hire, isBusy } = useCalendarActions();
const place = computed(() => KINDS[props.kind].place);
const crew = computed(() => props.move.helpers[place.value]);
const state = computed(() => crewState(props.move, place.value, today.value));
const busy = computed(() => isBusy(`crew-${props.move.id}-${place.value}`));
const signature = computed(() =>
  [crew.value.by, crew.value.at && hubDayLabel(crew.value.at)]
    .filter(Boolean)
    .join(', ')
);
// "Faltam 2 ajudantes"; the details already say it with the button.
const text = computed(() => {
  const { count } = crew.value;
  const one = count === 1;
  if (state.value === 'hired')
    return `${helpersText(count)} ${one ? 'contratado' : 'contratados'}`;
  return state.value === 'pending' && !props.full
    ? `${one ? 'Falta' : 'Faltam'} ${helpersText(count)}`
    : helpersText(count);
});
const EMPTY = { none: 'Sem ajudantes', unknown: 'Não informado no perfil' };
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="cal-crew" :class="[`is-${state}`, { 'is-full': full }]">
    <span v-if="full" class="cal-crew__place">{{ KINDS[kind].name }}</span>
    <p v-if="EMPTY[state]" class="cal-crew__text cal-muted">
      {{ EMPTY[state] }}
    </p>
    <template v-else>
      <p class="cal-crew__text">
        <Icon
          :icon="
            state === 'hired'
              ? 'i-lucide-circle-check'
              : 'i-lucide-user-round-plus'
          "
          class="cal-crew__icon"
        />
        <span>
          <b>{{ text }}</b>
          <small v-if="full && state === 'hired' && signature">
            {{ signature }}
          </small>
        </span>
      </p>
      <button
        v-if="state === 'pending'"
        type="button"
        class="fin-btn is-good cal-crew__btn"
        :disabled="busy"
        :aria-label="`Já contratei ${helpersText(crew.count)} para a ${KINDS[
          kind
        ].name.toLowerCase()} de ${move.name}`"
        @click.stop="hire(move, place, true)"
      >
        {{ busy ? 'Salvando…' : 'Já contratei' }}
      </button>
      <button
        v-else-if="state === 'hired' && full"
        type="button"
        class="fin-btn is-plain cal-crew__btn"
        :disabled="busy"
        @click.stop="hire(move, place, false)"
      >
        {{ busy ? 'Salvando…' : 'Desfazer' }}
      </button>
    </template>
  </div>
</template>

<style scoped>
.cal-crew {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  justify-content: space-between;
  min-height: 2rem;
}

.cal-crew__place {
  flex-shrink: 0;
  width: 3.75rem;
  font-size: var(--t-sm);
  color: var(--f-ink-2);
}

.cal-crew__text {
  display: flex;
  flex: 1;
  gap: 0.375rem;
  align-items: center;
  min-width: 0;
  margin: 0;
  font-size: var(--t-sm);
  line-height: 1.3;
  color: var(--f-ink);
}

.cal-crew__text b {
  font-weight: 600;
}

.cal-crew__text.cal-muted {
  color: var(--f-ink-2);
}

.cal-crew__text small {
  display: block;
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}

.cal-crew__icon {
  flex-shrink: 0;
  width: 1rem;
  height: 1rem;
  color: var(--f-ink-3);
}

.is-pending .cal-crew__icon,
.is-pending .cal-crew__text {
  color: var(--f-amber);
}

.is-hired .cal-crew__icon {
  color: var(--f-sage);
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
