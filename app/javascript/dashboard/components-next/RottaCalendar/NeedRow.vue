<script setup>
import { computed } from 'vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import { useCalendarActions } from './actions';
import {
  KINDS,
  crewText,
  relativeDay,
  shortDay,
} from 'dashboard/helper/rottaCalendar';

// One thing that waits for a person, with the answer one click away.
const props = defineProps({ need: { type: Object, required: true } });

const { today, open, hire, mark, isBusy } = useCalendarActions();
const busy = computed(() => {
  const { type, move, role, place, kind } = props.need;
  return isBusy(
    type === 'confirm'
      ? `done-${move.id}-${kind}`
      : `crew-${move.id}-${role}-${place}`
  );
});
const text = computed(() => {
  const { type, kind, day, request } = props.need;
  if (type === 'confirm')
    return `${KINDS[kind].name} era ${shortDay(day, today.value)}. Já foi feita?`;
  if (type === 'crew') {
    const crew = crewText(props.need);
    const what = `${crew.charAt(0).toUpperCase()}${crew.slice(1)} na ${KINDS[kind].name.toLowerCase()}`;
    return day === '9999'
      ? what
      : `${what}, ${shortDay(day, today.value)} (${relativeDay(day, today.value)})`;
  }
  if (type === 'request') {
    const what = request.reason === 'feita' ? 'feita em' : 'em';
    return `${KINDS[request.kind].name} ${what} ${shortDay(request.date, today.value)}? Conferir`;
  }
  return 'Falta a data de entrega';
});
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <li class="cal-need">
    <button type="button" class="cal-need__main" @click="open(need.move.id)">
      <Avatar
        :name="need.move.name"
        :src="need.move.photo || ''"
        :size="32"
        rounded-full
        class="shrink-0"
      />
      <span class="cal-need__text">
        <b>{{ need.move.name }}</b>
        <span>{{ text }}</span>
      </span>
    </button>
    <button
      v-if="need.type === 'crew'"
      type="button"
      class="fin-btn is-good cal-need__btn"
      :disabled="busy"
      @click="hire(need.move, need, true)"
    >
      {{ busy ? 'Salvando…' : 'Já contratei' }}
    </button>
    <button
      v-else-if="need.type === 'confirm'"
      type="button"
      class="fin-btn is-good cal-need__btn"
      :disabled="busy"
      @click="mark(need.move, need.kind, true)"
    >
      {{ busy ? 'Salvando…' : KINDS[need.kind].done }}
    </button>
    <button
      v-else-if="need.type === 'delivery'"
      type="button"
      class="fin-btn cal-need__btn"
      @click="open(need.move.id, { edit: 'delivery' })"
    >
      Marcar
    </button>
    <button
      v-else
      type="button"
      class="fin-btn is-soft cal-need__btn"
      @click="open(need.move.id)"
    >
      Ver
    </button>
  </li>
</template>

<style scoped>
.cal-need {
  position: relative;
  display: flex;
  gap: 0.5rem;
  align-items: center;
  padding: 0.25rem 0.75rem 0.25rem 0;
  list-style: none;
}

.cal-need + .cal-need::before {
  position: absolute;
  top: 0;
  right: 0.75rem;
  left: 3.375rem;
  height: 0.5px;
  content: '';
  background: var(--f-line);
}

.cal-need__main {
  display: flex;
  flex: 1;
  gap: 0.625rem;
  align-items: center;
  min-width: 0;
  padding: 0.4375rem 0.25rem 0.4375rem 0.75rem;
  color: inherit;
  text-align: left;
  background: transparent;
  border: 0;
  border-radius: 0.75rem;
}

.cal-need__text {
  display: flex;
  flex-direction: column;
  min-width: 0;
  font-size: var(--t-sm);
  line-height: 1.35;
  color: var(--f-amber);
}

.cal-need__text b {
  overflow: hidden;
  font-weight: 600;
  color: var(--f-ink);
  text-overflow: ellipsis;
  white-space: nowrap;
}

.cal-need__btn.cal-need__btn {
  flex-shrink: 0;
  min-height: 1.75rem;
  padding: 0.125rem 0.6875rem;
  font-size: var(--t-xs);
}

@media (hover: hover) and (pointer: fine) {
  .cal-need__main:hover {
    background: var(--f-field);
  }
}

@media (pointer: coarse) {
  .cal-need__btn.cal-need__btn {
    min-height: 2.375rem;
    padding-inline: 0.875rem;
    font-size: var(--t-sm);
  }
}
</style>
