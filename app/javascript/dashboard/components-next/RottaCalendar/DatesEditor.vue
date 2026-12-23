<script setup>
import { computed, reactive, ref } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { useCalendarActions } from './actions';
import {
  WEEKDAYS,
  dayNumber,
  longDay,
  monthOf,
  monthTitle,
  monthWeeks,
  shiftMonth,
  shortDay,
  weekdayName,
} from 'dashboard/helper/rottaCalendar';
import { holidayOf, holidayText } from 'dashboard/helper/rottaHolidays';

// Pickup (one day or a window) and delivery on a small calendar: choose what
// to change, touch the day, save.
const props = defineProps({
  move: { type: Object, required: true },
  focus: { type: String, default: 'pickup' },
});
const emit = defineEmits(['close']);

const { today, saveDates, isBusy } = useCalendarActions();
const dates = reactive({
  pickup: props.move.starts_on || '',
  end: props.move.ends_on || '',
  delivery: props.move.delivery_on || '',
});
const active = ref(props.focus);
const month = ref(monthOf(dates[active.value] || dates.pickup || today.value));
const title = computed(() => monthTitle(month.value));
const busy = computed(() => isBusy(`dates-${props.move.id}`));

const FIELDS = [
  { key: 'pickup', label: 'Coleta', kind: 'pickup', empty: 'Escolher o dia' },
  { key: 'end', label: 'Até', kind: 'pickup', empty: 'Mesmo dia' },
  { key: 'delivery', label: 'Entrega', kind: 'delivery', empty: 'Sem data' },
];
const choose = key => {
  active.value = key;
  const day = dates[key] || dates.pickup;
  if (day) month.value = monthOf(day);
};
const pick = day => {
  if (active.value === 'end' && day <= dates.pickup) {
    dates.end = '';
    if (day < dates.pickup) dates.pickup = day;
    return;
  }
  dates[active.value] = day;
  if (active.value === 'pickup' && dates.end && dates.end <= day)
    dates.end = '';
};

const lastPickup = computed(() => dates.end || dates.pickup);
const problem = computed(() => {
  if (!dates.pickup) return 'Escolha o dia da coleta.';
  if (dates.delivery && dates.delivery < lastPickup.value)
    return 'A entrega está antes da coleta. Escolha outro dia para uma delas.';
  return '';
});
// Worth knowing before promising the day; it never stops anybody.
const holidays = computed(() =>
  FIELDS.map(({ key, label }) => ({ label, day: dates[key] }))
    .filter(({ day }) => day && holidayOf(day))
    .map(
      ({ label, day }) =>
        `${label} em ${shortDay(day)}: ${holidayText(holidayOf(day))}.`
    )
);
const changed = computed(
  () =>
    dates.pickup !== (props.move.starts_on || '') ||
    dates.end !== (props.move.ends_on || '') ||
    dates.delivery !== (props.move.delivery_on || '')
);
const dayClass = day => ({
  'is-outside': monthOf(day) !== month.value,
  'is-today': day === today.value,
  'is-pickup': day >= dates.pickup && day <= lastPickup.value && dates.pickup,
  'is-delivery': day === dates.delivery,
  'is-holiday': holidayOf(day),
  'is-road': dates.delivery && day > lastPickup.value && day < dates.delivery,
});
const describe = day => {
  const marks = dayClass(day);
  return [
    `${weekdayName(day)}, ${longDay(day, today.value)}`,
    marks['is-pickup'] && 'coleta',
    marks['is-delivery'] && 'entrega',
    marks['is-holiday'] && holidayText(marks['is-holiday']),
  ]
    .filter(Boolean)
    .join(', ');
};
const save = async () => {
  if (problem.value || !changed.value) return;
  const saved = await saveDates(props.move, {
    starts_on: dates.pickup,
    ends_on: dates.end,
    delivery_on: dates.delivery,
  });
  if (saved) emit('close');
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <section class="fin-card cal-edit" aria-label="Mudar as datas">
    <div class="cal-edit__fields">
      <div
        v-for="field in FIELDS"
        :key="field.key"
        class="cal-edit__field"
        :class="[`is-${field.kind}`, { 'is-on': active === field.key }]"
      >
        <button
          type="button"
          :aria-pressed="active === field.key"
          @click="choose(field.key)"
        >
          <span>{{ field.label }}</span>
          <b :class="{ 'is-empty': !dates[field.key] }">
            {{ dates[field.key] ? shortDay(dates[field.key]) : field.empty }}
          </b>
        </button>
        <button
          v-if="field.key !== 'pickup' && dates[field.key]"
          type="button"
          class="cal-edit__clear"
          :aria-label="
            field.key === 'end'
              ? 'Coleta em um dia só'
              : 'Tirar a data de entrega'
          "
          @click="dates[field.key] = ''"
        >
          <Icon icon="i-lucide-x" />
        </button>
      </div>
    </div>

    <div class="cal-edit__month">
      <button
        type="button"
        aria-label="Mês anterior"
        @click="month = shiftMonth(month, -1)"
      >
        <Icon icon="i-lucide-chevron-left" />
      </button>
      <b aria-live="polite">{{ title.name }} {{ title.year }}</b>
      <button
        type="button"
        aria-label="Próximo mês"
        @click="month = shiftMonth(month, 1)"
      >
        <Icon icon="i-lucide-chevron-right" />
      </button>
    </div>
    <div class="cal-edit__grid">
      <span v-for="name in WEEKDAYS" :key="name" aria-hidden="true">
        {{ name.charAt(0) }}
      </span>
      <template v-for="week in monthWeeks(month)">
        <button
          v-for="day in week"
          :key="day"
          type="button"
          :class="dayClass(day)"
          :aria-label="describe(day)"
          :title="holidayOf(day) ? holidayText(holidayOf(day)) : null"
          @click="pick(day)"
        >
          {{ dayNumber(day) }}
        </button>
      </template>
    </div>

    <p v-if="problem" class="cal-edit__problem" role="alert">{{ problem }}</p>
    <p v-for="text in holidays" :key="text" class="cal-edit__holiday">
      <Icon icon="i-lucide-party-popper" />{{ text }}
    </p>
    <div class="cal-edit__actions">
      <button type="button" class="fin-btn" @click="emit('close')">
        Cancelar
      </button>
      <button
        type="button"
        class="fin-btn is-main"
        :disabled="Boolean(problem) || !changed || busy"
        @click="save"
      >
        {{ busy ? 'Salvando…' : 'Salvar datas' }}
      </button>
    </div>
  </section>
</template>

<style scoped>
.cal-edit__holiday {
  display: flex;
  gap: 0.375rem;
  align-items: center;
  margin: 0.5rem 0 0;
  font-size: var(--t-xs);
  font-weight: 600;
  color: var(--c-holiday);
}

.cal-edit__holiday > :first-child {
  flex-shrink: 0;
  width: 0.875rem;
  height: 0.875rem;
}

.cal-edit__grid button.is-holiday:not(.is-pickup, .is-delivery) {
  font-weight: 700;
  color: var(--c-holiday);
}

.cal-edit__fields {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 0.375rem;
}

.cal-edit__field {
  position: relative;
}

.cal-edit__field > button:first-child {
  display: flex;
  flex-direction: column;
  width: 100%;
  padding: 0.4375rem 0.5rem;
  font-size: var(--t-xs);
  color: var(--f-ink-2);
  text-align: left;
  background: var(--f-field);
  border: 0;
  border-radius: 0.625rem;
  transition:
    background-color 150ms ease,
    box-shadow 150ms ease;
}

.cal-edit__field b {
  overflow: hidden;
  font-size: var(--t-sm);
  font-weight: 650;
  color: var(--k);
  text-overflow: ellipsis;
  white-space: nowrap;
}

.cal-edit__field b.is-empty {
  font-weight: 500;
  color: var(--f-ink-2);
}

.cal-edit__field.is-on > button:first-child {
  background: var(--k-soft);
  box-shadow: inset 0 0 0 1.5px var(--k);
}

.cal-edit__clear {
  position: absolute;
  top: 0.125rem;
  right: 0.125rem;
  display: grid;
  place-items: center;
  width: 1.375rem;
  height: 1.375rem;
  font-size: var(--t-xs);
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
  border-radius: 999px;
}

.cal-edit__month {
  display: flex;
  align-items: center;
  justify-content: space-between;
  margin: 0.75rem 0 0.25rem;
  font-size: var(--t-sm);
}

.cal-edit__month b {
  font-weight: 650;
}

.cal-edit__month button {
  display: grid;
  place-items: center;
  width: 2rem;
  height: 2rem;
  font-size: 1rem;
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
  border-radius: 999px;
}

.cal-edit__grid {
  display: grid;
  grid-template-columns: repeat(7, minmax(0, 1fr));
  row-gap: 0.125rem;
}

.cal-edit__grid span {
  padding: 0.25rem 0;
  font-size: var(--t-2xs);
  font-weight: 600;
  color: var(--f-ink-3);
  text-align: center;
}

.cal-edit__grid button {
  height: 2.125rem;
  padding: 0;
  font-size: var(--t-sm);
  font-weight: 500;
  color: var(--f-ink);
  background: transparent;
  border: 0;
  border-radius: 0.5625rem;
}

.cal-edit__grid .is-outside {
  color: var(--f-ink-3);
}

.cal-edit__grid .is-today {
  font-weight: 750;
  color: var(--f-accent);
}

.cal-edit__grid .is-road {
  background: var(--f-field);
  border-radius: 0;
}

.cal-edit__grid .is-pickup,
.cal-edit__grid .is-delivery {
  font-weight: 700;
  color: #fff;
  background: var(--k-fill);
}

.cal-edit__grid .is-pickup.is-delivery {
  background: linear-gradient(135deg, #397a53 50%, #a8483d 50%);
}

.cal-edit__problem {
  margin: 0.625rem 0 0;
  font-size: var(--t-sm);
  color: var(--f-brick);
}

.cal-edit__actions {
  display: grid;
  grid-template-columns: 1fr 1.4fr;
  gap: 0.5rem;
  margin-top: 0.75rem;
}

@media (hover: hover) and (pointer: fine) {
  .cal-edit__grid button:hover:not(.is-pickup, .is-delivery),
  .cal-edit__month button:hover,
  .cal-edit__clear:hover {
    background: var(--f-accent-soft);
  }
}

@media (pointer: coarse) {
  .cal-edit__grid button {
    height: 2.625rem;
    font-size: 0.9375rem;
  }

  .cal-edit__month button {
    width: 2.5rem;
    height: 2.5rem;
  }
}
</style>
