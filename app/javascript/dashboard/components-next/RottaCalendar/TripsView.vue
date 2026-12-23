<script setup>
import { computed } from 'vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import {
  WEEKDAYS,
  addDays,
  dateRange,
  dayNumber,
  diffDays,
  isOver,
  lastDay,
  pendingCrew,
  plural,
  shortDay,
  tripBars,
  tripProgress,
  tripStatus,
  weekday,
} from 'dashboard/helper/rottaCalendar';
import { holidayOf, holidayText } from 'dashboard/helper/rottaHolidays';

// Every trip of the month on its own line, from the truck to the box.
const props = defineProps({
  month: { type: String, required: true },
  moves: { type: Array, required: true },
  today: { type: String, required: true },
  selectedId: { type: Number, default: null },
  selectedDay: { type: String, default: '' },
  compact: { type: Boolean, default: false },
});
const emit = defineEmits(['move', 'day']);

const first = computed(() => `${props.month}-01`);
const last = computed(() => lastDay(props.month));
const days = computed(() =>
  Array.from({ length: diffDays(first.value, last.value) + 1 }, (_, index) => {
    const day = addDays(first.value, index);
    const holiday = holidayOf(day);
    return { day, week: weekday(day), holiday };
  })
);
// Which roles are still missing, whatever the place.
const waiting = move => {
  const missing = ['pickup', 'delivery'].flatMap(kind =>
    pendingCrew({ move, kind }, props.today)
  );
  return [...new Map(missing.map(crew => [crew.role, crew])).values()];
};
// The X goes from the truck to the box.
const span = bars => ({
  gridColumn: `${bars[0].from + 1} / ${bars[bars.length - 1].to + 2}`,
});
const trips = computed(() =>
  props.moves
    .map(move => ({
      move,
      bars: tripBars(move, first.value, last.value),
      status: tripStatus(move, props.today),
      progress: tripProgress(move, props.today),
      over: isOver(move),
      waiting: waiting(move),
      route: [move.origin, move.destination].filter(Boolean).join(' → '),
    }))
    .filter(({ bars }) => bars.length)
    .sort(
      (a, b) =>
        a.move.starts_on.localeCompare(b.move.starts_on) ||
        a.move.name.localeCompare(b.move.name, 'pt-BR')
    )
);
// The trips still to happen come first; the finished ones close the list.
const groups = computed(() => {
  const over = trips.value.filter(trip => trip.over);
  const open = trips.value.filter(trip => !trip.over);
  if (!over.length) return [{ key: 'all', list: open }];
  return [
    { key: 'open', list: open },
    {
      key: 'done',
      title: plural(over.length, 'viagem concluída', 'viagens concluídas'),
      list: over,
    },
  ];
});
const label = ({ move, status, waiting: missing }) =>
  [
    move.name,
    `coleta ${dateRange(move.starts_on, move.ends_on, props.today)}`,
    `entrega ${dateRange(move.delivery_on, null, props.today)}`,
    status.text,
    missing.length && 'falta contratar',
  ]
    .filter(Boolean)
    .join(', ');
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <ul v-if="compact" class="cal-cards">
    <template v-for="{ key, title, list } in groups" :key="key">
      <li v-if="title" class="cal-cards__group">{{ title }}</li>
      <li v-for="trip in list" :key="trip.move.id">
        <button
          type="button"
          class="cal-card"
          :class="{
            'is-selected': trip.move.id === selectedId,
            'is-done cal-x': trip.over,
          }"
          @click="emit('move', trip.move.id)"
        >
          <span class="cal-card__who">
            <Avatar
              :name="trip.move.name"
              :src="trip.move.photo || ''"
              :size="40"
              rounded-full
            />
            <span>
              <b>{{ trip.move.name }}</b>
              <span
                :class="{
                  'is-amber': ['open', 'late'].includes(trip.status.key),
                }"
              >
                {{ trip.status.text }}
              </span>
            </span>
            <span v-if="trip.waiting.length" class="cal-pill is-amber">
              <Icon
                v-for="crew in trip.waiting"
                :key="crew.role"
                :icon="crew.icon"
              />
              Contratar
            </span>
          </span>
          <span
            class="cal-card__road"
            :class="{ 'is-open': !trip.move.delivery_on }"
            :style="{ '--done': trip.progress }"
            aria-hidden="true"
          >
            <span class="cal-tile is-pickup"
              ><Icon icon="i-lucide-truck"
            /></span>
            <i />
            <span class="cal-tile is-delivery">
              <Icon icon="i-lucide-package-check" />
            </span>
          </span>
          <span class="cal-card__ends">
            <span class="is-pickup">
              <b>
                {{ dateRange(trip.move.starts_on, trip.move.ends_on, today) }}
              </b>
              {{ trip.move.origin || 'Origem não informada' }}
            </span>
            <span class="is-delivery">
              <b>{{ dateRange(trip.move.delivery_on, null, today) }}</b>
              {{ trip.move.destination || 'Destino não informado' }}
            </span>
          </span>
        </button>
      </li>
    </template>
  </ul>

  <div v-else class="cal-trips" :style="{ '--days': days.length }">
    <div class="cal-trips__table">
      <div class="cal-trips__head">
        <span class="cal-trips__corner">
          {{ plural(trips.length, 'viagem', 'viagens') }}
        </span>
        <div class="cal-trips__grid">
          <button
            v-for="{ day, week, holiday } in days"
            :key="day"
            type="button"
            :class="{
              'is-today': day === today,
              'is-selected': day === selectedDay,
              'is-holiday': holiday,
            }"
            :aria-label="
              [shortDay(day, today), holiday && holidayText(holiday)]
                .filter(Boolean)
                .join(', ')
            "
            :title="holiday ? holidayText(holiday) : null"
            @click="emit('day', day)"
          >
            <small>{{ WEEKDAYS[week].charAt(0) }}</small>
            <b>{{ dayNumber(day) }}</b>
          </button>
        </div>
      </div>
      <div class="cal-trips__body">
        <div class="cal-trips__shade cal-trips__grid" aria-hidden="true">
          <span
            v-for="{ day, week, holiday } in days"
            :key="day"
            :class="{
              'is-off': holiday?.national,
              'is-weekend': week === 0 || week === 6,
              'is-today': day === today,
            }"
          />
        </div>
        <template v-for="{ key, title, list } in groups" :key="key">
          <p v-if="title" class="cal-trips__group">
            <span>{{ title }}</span>
          </p>
          <button
            v-for="trip in list"
            :key="trip.move.id"
            type="button"
            class="cal-trips__row"
            :class="{
              'is-selected': trip.move.id === selectedId,
              'is-done': trip.over,
            }"
            :aria-label="label(trip)"
            :title="label(trip)"
            @click="emit('move', trip.move.id)"
          >
            <span class="cal-trips__who">
              <Avatar
                :name="trip.move.name"
                :src="trip.move.photo || ''"
                :size="32"
                rounded-full
              />
              <span>
                <b>{{ trip.move.name }}</b>
                <small>{{ trip.route || trip.status.text }}</small>
              </span>
              <span
                v-if="trip.waiting.length"
                class="cal-pill is-amber"
                title="Falta contratar"
              >
                <Icon
                  v-for="crew in trip.waiting"
                  :key="crew.role"
                  :icon="crew.icon"
                />
              </span>
            </span>
            <span class="cal-trips__grid cal-trips__track">
              <span
                v-for="bar in trip.bars"
                :key="bar.kind"
                class="cal-bar"
                :class="[
                  `is-${bar.kind}`,
                  { 'is-cut': bar.first < first, 'goes-on': bar.last > last },
                ]"
                :style="{ gridColumn: `${bar.from + 1} / ${bar.to + 2}` }"
              >
                <Icon v-if="bar.kind === 'pickup'" icon="i-lucide-truck" />
                <Icon
                  v-else-if="bar.kind === 'delivery'"
                  icon="i-lucide-package-check"
                />
                <Icon v-else-if="bar.kind === 'both'" icon="i-lucide-truck" />
                <template v-else-if="bar.kind === 'open'">sem data</template>
                <template v-else-if="bar.to > bar.from">
                  {{ plural(bar.days, 'dia', 'dias') }}
                </template>
              </span>
              <span
                v-if="trip.over"
                class="cal-trips__x cal-x"
                :style="span(trip.bars)"
              />
            </span>
          </button>
        </template>
      </div>
    </div>
  </div>
</template>

<style scoped>
.cal-trips {
  height: 100%;
  min-height: 0;
  overflow: auto;
  background: var(--f-card);
  border-radius: 1.125rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.cal-trips__table {
  --who: clamp(10.5rem, 26%, 16rem);

  position: relative;
  min-width: 52rem;
}

.cal-trips__head,
.cal-trips__row {
  display: grid;
  grid-template-columns: var(--who) minmax(0, 1fr);
}

.cal-trips__grid {
  display: grid;
  grid-template-columns: repeat(var(--days), minmax(0, 1fr));
}

.cal-trips__head {
  position: sticky;
  top: 0;
  z-index: 3;
  background: var(--f-card);
  border-bottom: 0.5px solid var(--f-line);
}

.cal-trips__corner {
  position: sticky;
  left: 0;
  z-index: 1;
  display: flex;
  align-items: center;
  padding: 0 0.875rem;
  font-size: var(--t-sm);
  font-weight: 600;
  color: var(--f-ink-2);
  background: var(--f-card);
}

.cal-trips__head button {
  display: flex;
  flex-direction: column;
  align-items: center;
  padding: 0.375rem 0;
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
}

.cal-trips__head small {
  font-size: var(--t-2xs);
}

.cal-trips__head b {
  display: grid;
  place-items: center;
  width: 1.375rem;
  height: 1.375rem;
  font-size: var(--t-xs);
  font-weight: 600;
  color: var(--f-ink);
  border-radius: 999px;
}

.cal-trips__head .is-holiday small,
.cal-trips__head .is-holiday b {
  color: var(--c-holiday);
}

.cal-trips__head .is-selected b {
  background: var(--f-accent-soft);
}

.cal-trips__head .is-today b {
  color: #fff;
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #ba6b42),
    var(--rotta-accent-bottom, #a45730)
  );
}

.cal-trips__body {
  position: relative;
}

.cal-trips__shade {
  position: absolute;
  inset: 0 0 0 var(--who);
  pointer-events: none;
}

.cal-trips__shade .is-weekend {
  background: rgb(var(--c-ink-rgb) / 0.035);
}

.cal-trips__shade .is-off {
  background: var(--c-holiday-soft);
}

.cal-trips__shade .is-today {
  background: linear-gradient(var(--f-accent), var(--f-accent)) center / 1.5px
    100% no-repeat;
}

.cal-trips__group {
  position: relative;
  z-index: 2;
  margin: 0;
  background: var(--f-paper);
  border-top: 0.5px solid var(--f-line);
  border-bottom: 0.5px solid var(--f-line);
}

.cal-trips__group span {
  position: sticky;
  left: 0;
  display: inline-block;
  padding: 0.375rem 0.875rem;
  font-size: var(--t-xs);
  font-weight: 600;
  color: var(--f-ink-2);
}

.cal-trips__row {
  position: relative;
  width: 100%;
  padding: 0;
  color: inherit;
  text-align: left;
  background: transparent;
  border: 0;
}

.cal-trips__row + .cal-trips__row {
  border-top: 0.5px solid var(--f-line);
}

.cal-trips__who {
  position: sticky;
  left: 0;
  z-index: 2;
  display: flex;
  gap: 0.5rem;
  align-items: center;
  min-width: 0;
  height: 3.25rem;
  padding: 0 0.625rem 0 0.75rem;
  background: var(--f-card);
}

.cal-trips__who > span:nth-child(2) {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0;
}

.cal-trips__who b,
.cal-trips__who small {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.cal-trips__who b {
  font-size: var(--t-sm);
  font-weight: 600;
}

.cal-trips__who small {
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}

.cal-trips__track {
  align-items: center;
}

.cal-trips__track > * {
  grid-row: 1;
}

/* A trip that is over: no colour, crossed out from the truck to the box. */
.cal-trips__x {
  height: 1.625rem;
  color: var(--f-ink);
  border-radius: 0.5rem;
}

.is-done .cal-bar.cal-bar {
  color: var(--f-ink-2);
  background: rgb(var(--c-ink-rgb) / 0.09);
}

.is-done .cal-trips__who b {
  font-weight: 550;
  color: var(--f-ink-2);
}

.is-done :is(.cal-trips__who, .cal-card__who) > :first-child {
  filter: grayscale(1);
  opacity: 0.75;
}

.cal-bar {
  display: flex;
  align-items: center;
  justify-content: center;
  min-width: 0;
  height: 1.625rem;
  overflow: hidden;
  font-size: var(--t-xs);
  font-weight: 600;
  white-space: nowrap;
}

.cal-bar.is-pickup,
.cal-bar.is-delivery,
.cal-bar.is-both {
  color: #fff;
  background: var(--k-fill);
}

.cal-bar.is-both {
  background: linear-gradient(105deg, #397a53 50%, #a8483d 50%);
  border-radius: 0.5rem;
}

.cal-bar.is-pickup {
  border-radius: 0.5rem 0 0 0.5rem;
}

.cal-bar.is-pickup:last-child {
  border-radius: 0.5rem;
}

.cal-bar.is-delivery {
  border-radius: 0 0.5rem 0.5rem 0;
}

.cal-bar.is-delivery:first-child {
  border-radius: 0.5rem;
}

.cal-bar.is-road {
  color: var(--f-ink-2);
  background: rgb(var(--c-ink-rgb) / 0.09);
}

.cal-bar.is-open {
  justify-content: flex-start;
  padding-left: 0.375rem;
  color: var(--f-amber);
  border: 1.5px dashed var(--f-amber);
  border-left: 0;
  border-radius: 0 0.5rem 0.5rem 0;
}

.cal-bar.is-cut {
  border-top-left-radius: 0;
  border-bottom-left-radius: 0;
}

.cal-bar.goes-on {
  border-top-right-radius: 0;
  border-bottom-right-radius: 0;
}

.cal-trips__row.is-selected .cal-trips__who,
.cal-trips__row.is-selected {
  background: color-mix(in srgb, var(--f-card), var(--f-accent) 11%);
}

/* Very wide screens: the whole name and route. */
@media (min-width: 1900px) {
  .cal-trips__table {
    --who: 24rem;
  }
}

/* Phones: a card per trip */
.cal-cards {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  padding: 0;
  margin: 0;
  list-style: none;
}

.cal-card {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  width: 100%;
  padding: 0.875rem;
  color: inherit;
  text-align: left;
  background: var(--f-card);
  border: 0;
  border-radius: 1.125rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.cal-cards__group {
  padding: 0.5rem 0.25rem 0;
  font-size: var(--t-sm);
  font-weight: 600;
  color: var(--f-ink-2);
}

.cal-card.is-done {
  background-color: color-mix(in srgb, var(--f-card), var(--f-ink) 4%);
}

.cal-card.is-done {
  text-shadow: var(--c-halo);
}

.cal-card.is-done .cal-card__who b,
.cal-card.is-done .cal-card__ends b {
  color: var(--f-ink-2);
}

.cal-card.is-done .cal-tile {
  background: var(--f-ink-3);
}

.cal-card.is-done .cal-card__road i::after {
  background: var(--f-ink-3);
}

.cal-card__who {
  display: flex;
  gap: 0.625rem;
  align-items: center;
}

.cal-card__who > span:nth-child(2) {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0;
  font-size: var(--t-sm);
  color: var(--f-ink-2);
}

.cal-card__who .is-amber:not(.cal-pill) {
  color: var(--f-amber);
}

.cal-card__who b {
  overflow: hidden;
  font-size: 0.9375rem;
  font-weight: 600;
  color: var(--f-ink);
  text-overflow: ellipsis;
  white-space: nowrap;
}

.cal-card__road {
  display: flex;
  gap: 0.375rem;
  align-items: center;
}

.cal-card__road i {
  position: relative;
  flex: 1;
  height: 0.3125rem;
  overflow: hidden;
  background: rgb(var(--c-ink-rgb) / 0.11);
  border-radius: 999px;
}

.cal-card__road i::after {
  position: absolute;
  inset: 0;
  content: '';
  background: linear-gradient(90deg, #4f976b, #7d9a66);
  border-radius: inherit;
  transform: scaleX(var(--done));
  transform-origin: left;
}

.cal-card__road.is-open i {
  background: repeating-linear-gradient(
    90deg,
    var(--f-amber) 0 5px,
    transparent 5px 10px
  );
  opacity: 0.55;
}

.cal-card__ends {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 0.75rem;
  font-size: var(--t-sm);
  color: var(--f-ink-2);
}

.cal-card__ends span:last-child {
  text-align: right;
}

.cal-card__ends b {
  display: block;
  font-weight: 650;
  color: var(--k);
}

@media (hover: hover) and (pointer: fine) {
  .cal-trips__row:hover:not(.is-selected) .cal-trips__who {
    background: color-mix(in srgb, var(--f-card), var(--f-ink) 4%);
  }

  .cal-trips__head button:hover b {
    background: var(--f-field);
  }

  .cal-trips__head .is-today:hover b {
    background: var(--f-accent);
  }
}
</style>
