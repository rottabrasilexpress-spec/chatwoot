<script setup>
import { computed, ref, watch } from 'vue';
import EventRow from './EventRow.vue';
import {
  addDays,
  diffDays,
  eventsOn,
  lastDay,
  longDay,
  monthOf,
  plural,
  relativeDay,
  weekdayName,
} from 'dashboard/helper/rottaCalendar';
import { holidayOf, holidayText } from 'dashboard/helper/rottaHolidays';

// The month as a list, day after day. In the current month it starts today.
const props = defineProps({
  month: { type: String, required: true },
  events: { type: Array, required: true },
  today: { type: String, required: true },
  selectedId: { type: Number, default: null },
});

const showPast = ref(false);
watch(
  () => props.month,
  () => {
    showPast.value = false;
  }
);
const groups = computed(() => {
  const first = `${props.month}-01`;
  const count = diffDays(first, lastDay(props.month)) + 1;
  return Array.from({ length: count }, (_, index) => addDays(first, index))
    .map(day => ({
      day,
      list: eventsOn(props.events, day),
      holiday: holidayOf(day),
    }))
    .filter(({ list }) => list.length);
});
const current = computed(() => monthOf(props.today) === props.month);
const past = computed(() =>
  current.value ? groups.value.filter(({ day }) => day < props.today) : []
);
const shown = computed(() =>
  showPast.value
    ? groups.value
    : groups.value.filter(({ day }) => !current.value || day >= props.today)
);
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="cal-agenda">
    <button
      v-if="past.length"
      type="button"
      class="fin-btn is-plain"
      :aria-expanded="showPast"
      @click="showPast = !showPast"
    >
      {{
        showPast
          ? 'Esconder os dias que já passaram'
          : `Mostrar ${plural(past.length, 'dia que já passou', 'dias que já passaram')}`
      }}
    </button>
    <section v-for="{ day, list, holiday } in shown" :key="day">
      <h2>
        <b>{{ weekdayName(day) }}</b>
        {{ longDay(day, today) }}
        <span :class="{ 'is-today': day === today }">
          {{ relativeDay(day, today) }}
        </span>
        <small v-if="holiday" class="cal-pill is-holiday">
          {{ holidayText(holiday) }}
        </small>
      </h2>
      <ul>
        <EventRow
          v-for="event in list"
          :key="event.key"
          :event="event"
          :selected="event.id === selectedId"
        />
      </ul>
    </section>
    <p v-if="!shown.length && past.length" class="cal-agenda__end">
      Nenhuma coleta ou entrega até o fim do mês.
    </p>
  </div>
</template>

<style scoped>
/* As many days side by side as fit. */
.cal-agenda {
  display: grid;
  grid-template-columns: repeat(auto-fill, minmax(min(100%, 24rem), 1fr));
  gap: 1rem 1.25rem;
  align-items: start;
}

.cal-agenda > .fin-btn {
  grid-column: 1 / -1;
  justify-self: start;
}

.cal-agenda h2 {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
  align-items: baseline;
  padding: 0 0.25rem;
  margin: 0 0 0.375rem;
  font-size: var(--t-md);
  font-weight: 400;
  color: var(--f-ink-2);
}

.cal-agenda h2 b {
  font-weight: 650;
  color: var(--f-ink);
}

.cal-agenda h2 span {
  margin-left: auto;
  font-size: var(--t-sm);
}

.cal-agenda h2 .is-today {
  font-weight: 650;
  color: var(--f-accent);
}

.cal-agenda ul {
  padding: 0;
  margin: 0;
  background: var(--f-card);
  border-radius: 1.125rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.cal-agenda__end {
  grid-column: 1 / -1;
  padding: 1.25rem;
  margin: 0;
  font-size: var(--t-md);
  color: var(--f-ink-2);
  text-align: center;
  background: var(--f-field);
  border-radius: 1.125rem;
}
</style>
