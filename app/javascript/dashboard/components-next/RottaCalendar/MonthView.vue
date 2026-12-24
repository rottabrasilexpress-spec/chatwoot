<script setup>
import { computed, nextTick, onUnmounted, ref } from 'vue';
import { useElementSize } from '@vueuse/core';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import EventChip from './EventChip.vue';
import {
  holidayOf,
  holidayShort,
  holidayText,
} from 'dashboard/helper/rottaHolidays';
import {
  FILTERS,
  KINDS,
  WEEKDAYS,
  addDays,
  dayNumber,
  diffDays,
  eventsOn,
  fitWeek,
  longDay,
  monthOf,
  monthWeeks,
  plural,
  weekLines,
  weekdayName,
} from 'dashboard/helper/rottaCalendar';

const props = defineProps({
  month: { type: String, required: true },
  events: { type: Array, required: true },
  today: { type: String, required: true },
  selectedDay: { type: String, default: '' },
  selectedId: { type: Number, default: null },
  // Phones: numbers on the days, and the list of the day below.
  compact: { type: Boolean, default: false },
});
const emit = defineEmits(['day', 'event', 'drop', 'shift']);

// In rem, as in the styles: people choose the size of the text.
const HEAD = 2.0625;
const LINE = { tight: 1.6875, roomy: 1.9375 };
const ROOMY_DAY = 200;
const SNUG_DAY = 150;
const PLACE_DAY = 250;
const rem = () =>
  parseFloat(getComputedStyle(document.documentElement).fontSize) || 16;
const box = ref(null);
const { width, height } = useElementSize(box);
const roomy = computed(() => !props.compact && width.value / 7 >= ROOMY_DAY);

const snug = computed(() => width.value / 7 < SNUG_DAY);

const dayInfo = day => {
  const all = eventsOn(props.events, day);
  const list = all.filter(({ done }) => !done);
  const holiday = holidayOf(day);
  const pickups = list.filter(({ kind }) => kind === 'pickup').length;
  const deliveries = list.length - pickups;
  const waiting = list.some(
    event =>
      FILTERS.crew(event, props.today) || FILTERS.dates(event, props.today)
  );
  const over = all.filter(event => event.over).length;
  // Already on the truck: done, but the move goes on.
  const collected = all.length - list.length - over;
  const parts = [
    `${weekdayName(day)}, ${longDay(day, props.today)}`,
    pickups && plural(pickups, 'coleta', 'coletas'),
    deliveries && plural(deliveries, 'entrega', 'entregas'),
    collected && plural(collected, 'já coletada', 'já coletadas'),
    over && plural(over, 'concluída', 'concluídas'),
    waiting && 'com pendência',
    holiday && holidayText(holiday),
  ];
  return {
    day,
    pickups,
    deliveries,
    over,
    collected,
    waiting,
    holiday,
    outside: monthOf(day) !== props.month,
    label: parts.filter(Boolean).join(', '),
  };
};
const weeks = computed(() => {
  const list = monthWeeks(props.month);
  const line = roomy.value ? LINE.roomy : LINE.tight;
  const room = Math.floor((height.value / list.length / rem() - HEAD) / line);
  return list.map(days => ({
    days: days.map(dayInfo),
    line: Math.max(room, 1),
    ...fitWeek(weekLines(props.events, days), Math.max(room, 1)),
  }));
});

const holidays = computed(() =>
  weeks.value
    .flatMap(({ days }) => days)
    .filter(({ holiday, outside }) => holiday && !outside)
);

// The pickup and the delivery of the same client light up together.
const hovered = ref(null);

const focusDay = async day => {
  emit('day', day);
  await nextTick();
  await nextTick();
  box.value?.querySelector(`[data-day="${day}"] .cal-day__button`)?.focus();
};
const KEYS = { ArrowLeft: -1, ArrowRight: 1, ArrowUp: -7, ArrowDown: 7 };
const onKey = (event, day) => {
  if (!KEYS[event.key] || event.altKey || event.metaKey || event.ctrlKey)
    return;
  event.preventDefault();
  focusDay(addDays(day, KEYS[event.key]));
};

// ---- Dragging an event to another day, with the mouse. The change is only
// proposed: the page asks before saving.
const drag = ref(null);
let press = null;
let skipClick = false;

const dayAt = (x, y) => {
  const rows = [...(box.value?.querySelectorAll('.cal-week') || [])];
  const index = rows.findIndex(row => {
    const { top, bottom } = row.getBoundingClientRect();
    return y >= top && y < bottom;
  });
  if (index < 0) return '';
  const week = rows[index].getBoundingClientRect();
  const column = Math.floor(((x - week.left) / week.width) * 7);
  return weeks.value[index].days[column]?.day || '';
};
const targetOf = over => {
  if (!over || !press) return '';
  const first = addDays(press.event.first, diffDays(press.day, over));
  return first === press.event.first ? '' : first;
};
const onMove = event => {
  if (!press) return;
  const far = Math.hypot(event.clientX - press.x, event.clientY - press.y) > 6;
  if (!drag.value && !far) return;
  event.preventDefault();
  drag.value = {
    x: event.clientX,
    y: event.clientY,
    event: press.event,
    over: dayAt(event.clientX, event.clientY),
  };
};
const endDrag = () => {
  window.removeEventListener('pointermove', onMove);
  // eslint-disable-next-line no-use-before-define
  window.removeEventListener('pointerup', onUp);
  // eslint-disable-next-line no-use-before-define
  window.removeEventListener('keydown', onEscape, true);
  window.removeEventListener('pointercancel', endDrag);
  press = null;
  drag.value = null;
};
const onUp = () => {
  if (drag.value) {
    skipClick = true;
    window.setTimeout(() => {
      skipClick = false;
    }, 0);
    const day = targetOf(drag.value.over);
    if (day) emit('drop', { event: drag.value.event, day });
  }
  endDrag();
};
const onEscape = event => {
  if (event.key !== 'Escape') return;
  event.stopPropagation();
  skipClick = true;
  endDrag();
};
const onPress = (event, segment) => {
  skipClick = false;
  if (event.button !== 0 || event.pointerType !== 'mouse') return;
  const day = dayAt(event.clientX, event.clientY);
  if (!day) return;
  press = { event: segment, day, x: event.clientX, y: event.clientY };
  window.addEventListener('pointermove', onMove);
  window.addEventListener('pointerup', onUp);
  window.addEventListener('keydown', onEscape, true);
  window.addEventListener('pointercancel', endDrag);
};
const pick = segment => {
  if (!skipClick) emit('event', segment);
  skipClick = false;
};
onUnmounted(endDrag);

// ---- Swiping between months on a phone.
let touch = null;
const onTouchStart = event => {
  const { clientX: x, clientY: y } = event.touches[0];
  touch = event.touches.length === 1 ? { x, y } : null;
};
const onTouchEnd = event => {
  if (!touch) return;
  const { clientX, clientY } = event.changedTouches[0];
  const moved = clientX - touch.x;
  if (Math.abs(moved) > 56 && Math.abs(clientY - touch.y) < 40)
    emit('shift', moved < 0 ? 1 : -1);
  touch = null;
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div
    class="cal-month"
    :class="{
      'is-compact': compact,
      'is-roomy': roomy,
      'is-dragging': drag,
    }"
    @touchstart.passive="onTouchStart"
    @touchend.passive="onTouchEnd"
  >
    <div class="cal-month__names" aria-hidden="true">
      <span v-for="name in WEEKDAYS" :key="name">
        {{ compact ? name.charAt(0) : name }}
      </span>
    </div>
    <div ref="box" class="cal-month__weeks">
      <div v-for="week in weeks" :key="week.days[0].day" class="cal-week">
        <div
          v-for="info in week.days"
          :key="info.day"
          class="cal-day"
          :class="{
            'is-outside': info.outside,
            'is-today': info.day === today,
            'is-selected': info.day === selectedDay,
            'is-holiday': info.holiday,
            'is-off': info.holiday?.national,
            'is-target': drag && targetOf(drag.over) && info.day === drag.over,
          }"
          :data-day="info.day"
        >
          <button
            type="button"
            class="cal-day__button"
            :tabindex="info.day === (selectedDay || today) ? 0 : -1"
            :aria-label="info.label"
            :aria-pressed="info.day === selectedDay"
            @click="emit('day', info.day)"
            @keydown="onKey($event, info.day)"
          >
            <span class="cal-day__number">{{ dayNumber(info.day) }}</span>
            <span
              v-if="info.holiday && !compact"
              class="cal-day__holiday"
              :title="holidayText(info.holiday)"
            >
              {{ snug ? holidayShort(info.holiday) : info.holiday.name }}
            </span>
            <span
              v-if="compact || !snug || !info.holiday"
              class="cal-day__counts"
            >
              <span v-if="info.pickups" class="is-pickup">
                <Icon v-if="!compact" :icon="KINDS.pickup.icon" />
                {{ info.pickups }}
              </span>
              <span v-if="info.deliveries" class="is-delivery">
                <Icon v-if="!compact" :icon="KINDS.delivery.icon" />
                {{ info.deliveries }}
              </span>
              <span v-if="info.collected && compact" class="is-collected">
                <Icon icon="i-lucide-check" />
                <template v-if="info.collected > 1">
                  {{ info.collected }}
                </template>
              </span>
              <span v-if="info.over && compact" class="is-over">
                <Icon icon="i-lucide-x" />
                <template v-if="info.over > 1">{{ info.over }}</template>
              </span>
            </span>
            <span v-if="compact && info.waiting" class="cal-day__alert" />
          </button>
        </div>
        <div v-if="!compact" class="cal-week__lines">
          <EventChip
            v-for="segment in week.shown"
            :key="segment.key"
            :event="segment"
            :today="today"
            :selected="segment.id === selectedId"
            :paired="segment.id === hovered && segment.id !== selectedId"
            :roomy="roomy"
            :snug="snug"
            :with-place="width / 7 >= PLACE_DAY"
            :class="{ 'is-lifted': drag?.event.key === segment.key }"
            :style="{
              gridColumn: `${segment.from + 1} / ${segment.to + 2}`,
              gridRow: segment.line + 1,
            }"
            @click="pick(segment)"
            @pointerdown="onPress($event, segment)"
            @dragstart.prevent
            @mouseenter="hovered = segment.id"
            @mouseleave="hovered = null"
          />
          <template v-for="(count, index) in week.hidden">
            <button
              v-if="count"
              :key="week.days[index].day"
              type="button"
              class="cal-more"
              :style="{ gridColumn: index + 1, gridRow: week.line }"
              :aria-label="`Mostrar mais ${count} em ${longDay(week.days[index].day)}`"
              @click="emit('day', week.days[index].day)"
            >
              +{{ count }} mais
            </button>
          </template>
        </div>
      </div>
    </div>
    <p v-if="compact && holidays.length" class="cal-month__off">
      <span v-for="item in holidays" :key="item.day">
        <b>{{ dayNumber(item.day) }}</b>
        {{ item.holiday.name }}
      </span>
    </p>
    <Teleport to="body">
      <div
        v-if="drag"
        class="rotta-fin rotta-cal cal-ghost"
        :style="{ transform: `translate(${drag.x}px, ${drag.y}px)` }"
        aria-hidden="true"
      >
        <EventChip :event="drag.event" :today="today" selected />
      </div>
    </Teleport>
  </div>
</template>

<style scoped>
.cal-month {
  display: flex;
  flex-direction: column;
  min-width: 0;
  height: 100%;
  min-height: 0;
  overflow: hidden;
  background: var(--f-card);
  border-radius: 1.125rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.cal-month.is-dragging,
.cal-month.is-dragging :deep(*) {
  cursor: grabbing !important;
}

.cal-month__names {
  display: grid;
  flex-shrink: 0;
  grid-template-columns: repeat(7, minmax(0, 1fr));
  border-bottom: 0.5px solid var(--f-line);
}

.cal-month__names span {
  padding: 0.5rem 0.625rem;
  font-size: var(--t-xs);
  font-weight: 550;
  color: var(--f-ink-2);
}

.cal-month__weeks {
  display: grid;
  flex: 1;
  grid-auto-rows: minmax(6.25rem, 1fr);
  min-height: 0;
  overflow-y: auto;
}

.cal-week {
  position: relative;
  display: grid;
  grid-template-columns: repeat(7, minmax(0, 1fr));
}

.cal-week + .cal-week {
  border-top: 0.5px solid var(--f-line);
}

.cal-day {
  position: relative;
  min-width: 0;
}

.cal-day + .cal-day {
  border-left: 0.5px solid var(--f-line);
}

/* Weekends a shade deeper, as in the calendars of the Mac. */
.cal-day:first-child,
.cal-day:last-of-type:nth-child(7) {
  background: rgb(var(--c-ink-rgb) / 0.025);
}

.cal-day__button {
  position: absolute;
  inset: 0;
  display: flex;
  align-items: flex-start;
  justify-content: space-between;
  width: 100%;
  padding: 0.3125rem 0.4375rem;
  color: var(--f-ink);
  text-align: left;
  background: transparent;
  border: 0;
  transition: background-color 140ms ease;
}

.cal-day.is-selected .cal-day__button {
  background: var(--f-accent-soft);
}

.cal-day.is-target .cal-day__button {
  background: var(--f-accent-soft);
  box-shadow: inset 0 0 0 2px var(--f-accent);
}

.cal-month .cal-day__button:focus-visible {
  outline-offset: -3px;
}

.cal-day__number {
  display: inline-grid;
  place-items: center;
  min-width: 1.5rem;
  height: 1.5rem;
  margin-left: -0.1875rem;
  font-size: var(--t-sm);
  font-weight: 550;
  border-radius: 999px;
}

.cal-day.is-outside .cal-day__number {
  color: var(--f-ink-3);
  opacity: 0.75;
}

.cal-day__holiday {
  flex: 1;
  min-width: 0;
  margin: 0 0.125rem;
  overflow: hidden;
  font-size: var(--t-xs);
  font-weight: 600;
  line-height: 1.5rem;
  color: var(--c-holiday);
  text-overflow: ellipsis;
  white-space: nowrap;
}

.cal-day.is-holiday .cal-day__number {
  color: var(--c-holiday);
}

.cal-day.is-off.is-off {
  background: var(--c-holiday-soft);
}

.cal-day.is-today .cal-day__number {
  font-weight: 700;
  color: #fff;
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #ba6b42),
    var(--rotta-accent-bottom, #a45730)
  );
  opacity: 1;
}

.cal-day__counts {
  display: inline-flex;
  gap: 0.3125rem;
  align-items: center;
  height: 1.5rem;
}

.cal-day__counts span {
  display: inline-flex;
  gap: 0.125rem;
  align-items: center;
  font-size: var(--t-xs);
  font-weight: 650;
  color: var(--k);
}

.cal-week__lines {
  position: absolute;
  inset: 2.0625rem 0 0.125rem;
  display: grid;
  grid-template-rows: none;
  grid-template-columns: repeat(7, minmax(0, 1fr));
  grid-auto-rows: 1.5rem;
  row-gap: 0.1875rem;
  align-content: start;
  overflow: hidden;
  pointer-events: none;
}

.is-roomy .cal-week__lines {
  grid-auto-rows: 1.75rem;
}

.cal-week__lines > * {
  pointer-events: auto;
}

.is-lifted.is-lifted {
  opacity: 0.35;
}

.cal-more {
  justify-self: start;
  height: 1.375rem;
  padding: 0 0.4375rem;
  margin: 0 0.1875rem;
  font-size: var(--t-xs);
  font-weight: 600;
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
  border-radius: 0.375rem;
}

.cal-ghost {
  position: fixed;
  top: -0.75rem;
  left: -1.5rem;
  z-index: 90;
  width: 10.5rem;
  pointer-events: none;
  filter: drop-shadow(0 8px 16px rgb(0 0 0 / 0.25));
}

.cal-ghost :deep(.cal-chip) {
  width: 100%;
}

/* Phones */
.is-compact.cal-month {
  height: auto;
}

.is-compact .cal-month__names span {
  padding: 0.4375rem 0 0.375rem;
  text-align: center;
}

.is-compact .cal-month__weeks {
  grid-auto-rows: 3.375rem;
  overflow: visible;
}

.is-compact .cal-day__button {
  flex-direction: column;
  align-items: center;
  justify-content: flex-start;
  padding: 0.25rem 0;
}

.is-compact .cal-day__number {
  min-width: 1.625rem;
  height: 1.625rem;
  margin: 0;
  font-size: 0.9375rem;
}

.is-compact .cal-day__counts {
  gap: 0.1875rem;
  height: 1.0625rem;
  margin-top: 0.0625rem;
}

.is-compact .cal-day__counts > span {
  justify-content: center;
  min-width: 1.0625rem;
  height: 1.0625rem;
  padding: 0 0.25rem;
  font-size: var(--t-2xs);
  font-weight: 700;
  color: color-mix(in srgb, var(--k), var(--f-ink) 20%);
  background: var(--k-soft);
  border-radius: 999px;
}

.is-compact .cal-day__counts .is-collected {
  color: var(--c-pickup);
  background: transparent;
  box-shadow: inset 0 0 0 1px var(--c-pickup-line);
}

.is-compact .cal-day__counts .is-over {
  color: var(--f-ink-2);
  background: var(--c-over);
}

.is-compact :is(.is-over, .is-collected) > :first-child {
  width: 0.75rem;
  height: 0.75rem;
}

/* The days are too narrow for the names. */
.cal-month__off {
  display: flex;
  flex-wrap: wrap;
  gap: 0 0.875rem;
  padding: 0.5rem 0.75rem;
  margin: 0;
  font-size: var(--t-xs);
  line-height: 1.5;
  color: var(--f-ink-2);
  border-top: 0.5px solid var(--f-line);
}

.cal-month__off b {
  font-weight: 650;
  color: var(--c-holiday);
}

.cal-day__alert {
  position: absolute;
  top: 0.3125rem;
  right: 0.375rem;
  width: 0.4375rem;
  height: 0.4375rem;
  background: var(--f-amber-fill);
  border-radius: 999px;
}

@media (hover: hover) and (pointer: fine) {
  .cal-day:not(.is-selected) .cal-day__button:hover {
    background: rgb(var(--c-ink-rgb) / 0.035);
  }

  .cal-more:hover {
    color: var(--f-ink);
    background: var(--f-field);
  }
}
</style>
