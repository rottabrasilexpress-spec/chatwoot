<script setup>
import { computed, ref } from 'vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import EventRow from './EventRow.vue';
import NeedRow from './NeedRow.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { useCalendarActions } from './actions';
import { holidayOf, holidayText } from 'dashboard/helper/rottaHolidays';
import {
  allNeeds,
  eventsOn,
  longDay,
  onTheRoad,
  plural,
  relativeDay,
  weekdayName,
} from 'dashboard/helper/rottaCalendar';

// The chosen day: what is picked up and delivered, who is on the road and,
// below, everything that still waits for the team.
const props = defineProps({
  day: { type: String, required: true },
  events: { type: Array, required: true },
  moves: { type: Array, required: true },
});

const NEEDS_SHOWN = 5;
const { today, open } = useCalendarActions();
const list = computed(() => eventsOn(props.events, props.day));
const holiday = computed(() => holidayOf(props.day));
const working = computed(
  () => props.day >= today.value && list.value.some(({ done }) => !done)
);
const road = computed(() => onTheRoad(props.moves, props.day));
const summary = computed(() => {
  const pickups = list.value.filter(({ kind }) => kind === 'pickup').length;
  const deliveries = list.value.length - pickups;
  return [
    pickups && plural(pickups, 'coleta', 'coletas'),
    deliveries && plural(deliveries, 'entrega', 'entregas'),
  ]
    .filter(Boolean)
    .join(' e ');
});
const needs = computed(() => allNeeds(props.moves, today.value));
const showAll = ref(false);
const shownNeeds = computed(() =>
  showAll.value ? needs.value : needs.value.slice(0, NEEDS_SHOWN)
);
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="cal-dayp">
    <header class="cal-dayp__head">
      <h2>{{ weekdayName(day) }}</h2>
      <p>{{ longDay(day, today) }}, {{ relativeDay(day, today) }}</p>
      <p v-if="holiday" class="cal-dayp__holiday">
        <Icon icon="i-lucide-party-popper" />
        <span>
          <b>{{ holidayText(holiday) }}</b>
          <template v-if="working">
            Confirme se o motorista, a equipe e o prédio trabalham neste dia.
          </template>
        </span>
      </p>
    </header>

    <section v-if="list.length" class="cal-group" :aria-label="summary">
      <h3 class="cal-group__title">{{ summary }}</h3>
      <ul class="cal-group__list">
        <EventRow v-for="event in list" :key="event.key" :event="event" />
      </ul>
    </section>
    <p v-else class="cal-dayp__empty">Nenhuma coleta ou entrega neste dia.</p>

    <section v-if="road.length" class="cal-group">
      <h3 class="cal-group__title">Na estrada neste dia</h3>
      <ul class="cal-group__list cal-road">
        <li v-for="move in road" :key="move.id">
          <button type="button" @click="open(move.id)">
            <Avatar
              :name="move.name"
              :src="move.photo || ''"
              :size="24"
              rounded-full
            />
            <b>{{ move.name }}</b>
            <span>chega {{ relativeDay(move.delivery_on, day) }}</span>
          </button>
        </li>
      </ul>
    </section>

    <section v-if="needs.length" class="cal-group">
      <h3 class="cal-group__title">
        Precisa de você
        <span class="cal-pill is-amber">{{ needs.length }}</span>
      </h3>
      <ul class="cal-group__list">
        <NeedRow v-for="need in shownNeeds" :key="need.key" :need="need" />
      </ul>
      <button
        v-if="needs.length > NEEDS_SHOWN"
        type="button"
        class="fin-btn is-plain cal-dayp__more"
        @click="showAll = !showAll"
      >
        {{ showAll ? 'Mostrar menos' : `Mostrar os ${needs.length}` }}
      </button>
    </section>
  </div>
</template>

<style scoped>
.cal-dayp {
  display: flex;
  flex-direction: column;
  gap: 1rem;
}

.cal-dayp__head h2 {
  margin: 0;
  font-size: 1.25rem;
  font-weight: 700;
  letter-spacing: -0.015em;
}

.cal-dayp__head p {
  margin: 0.0625rem 0 0;
  font-size: var(--t-md);
  color: var(--f-ink-2);
}

.cal-dayp__head .cal-dayp__holiday {
  display: flex;
  gap: 0.5rem;
  padding: 0.625rem 0.75rem;
  margin-top: 0.625rem;
  font-size: var(--t-sm);
  line-height: 1.4;
  color: var(--f-ink);
  background: var(--c-holiday-soft);
  border-radius: 0.875rem;
}

.cal-dayp__holiday > :first-child {
  flex-shrink: 0;
  width: 1.125rem;
  height: 1.125rem;
  color: var(--c-holiday);
}

.cal-dayp__holiday b {
  display: block;
  font-weight: 600;
  color: var(--c-holiday);
}

.cal-dayp__empty {
  padding: 1rem;
  margin: 0;
  font-size: var(--t-sm);
  color: var(--f-ink-2);
  text-align: center;
  background: var(--f-field);
  border-radius: 1rem;
}

.cal-dayp__more.cal-dayp__more {
  align-self: flex-start;
  margin-top: 0.25rem;
  font-size: var(--t-sm);
}

.cal-group {
  display: flex;
  flex-direction: column;
}

.cal-group__title {
  display: flex;
  gap: 0.375rem;
  align-items: center;
  padding: 0 0.25rem;
  margin: 0 0 0.375rem;
  font-size: var(--t-sm);
  font-weight: 600;
  color: var(--f-ink-2);
}

.cal-group__list {
  padding: 0;
  margin: 0;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.cal-road {
  padding: 0.25rem;
}

.cal-road li {
  list-style: none;
}

.cal-road button {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  width: 100%;
  min-height: 2.125rem;
  padding: 0.25rem 0.5rem;
  font-size: var(--t-sm);
  color: var(--f-ink-2);
  text-align: left;
  background: transparent;
  border: 0;
  border-radius: 0.75rem;
}

.cal-road b {
  flex: 1;
  min-width: 0;
  overflow: hidden;
  font-weight: 550;
  color: var(--f-ink);
  text-overflow: ellipsis;
  white-space: nowrap;
}

@media (hover: hover) and (pointer: fine) {
  .cal-road button:hover {
    background: var(--f-field);
  }
}
</style>
