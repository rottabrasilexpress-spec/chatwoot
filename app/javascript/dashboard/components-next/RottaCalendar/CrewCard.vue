<script setup>
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import CrewLine from './CrewLine.vue';
import { useCalendarActions } from './actions';
import {
  KINDS,
  crewOf,
  plural,
  shortDay,
} from 'dashboard/helper/rottaCalendar';

// What this move still needs people for, place by place: the first thing to
// read in the client's details while somebody is missing.
const props = defineProps({ move: { type: Object, required: true } });

const { today } = useCalendarActions();
const places = computed(() =>
  Object.entries(KINDS).map(([kind, { name, icon, place }]) => {
    const day =
      kind === 'pickup' ? props.move.starts_on : props.move.delivery_on;
    const city = props.move[place];
    const unknown = props.move.helpers[place].status === 'unknown';
    return {
      kind,
      icon,
      title: [name, day && shortDay(day, today.value)]
        .filter(Boolean)
        .join(' '),
      city,
      list: crewOf({ move: props.move, kind }, today.value),
      empty: unknown
        ? 'Ajudantes não informados no perfil'
        : 'Sem ajudantes e sem montagem',
    };
  })
);
const pending = computed(
  () =>
    places.value
      .flatMap(({ list }) => list)
      .filter(({ state }) => state === 'pending').length
);
const anyone = computed(() => places.value.some(({ list }) => list.length));
const title = computed(() => {
  if (pending.value) return 'Falta contratar';
  return anyone.value ? 'Equipe e serviços' : 'Equipe';
});
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <section
    class="fin-card cal-hire"
    :class="{ 'is-waiting': pending }"
    :aria-label="title"
  >
    <h3 class="cal-title">
      {{ title }}
      <span v-if="pending" class="cal-pill is-amber">
        {{ plural(pending, 'pendente', 'pendentes') }}
      </span>
    </h3>
    <div
      v-for="place in places"
      :key="place.kind"
      class="cal-hire__place"
      :class="`is-${place.kind}`"
    >
      <p class="cal-hire__where">
        <Icon :icon="place.icon" />
        <b>{{ place.title }}</b>
        <span v-if="place.city">{{ place.city }}</span>
      </p>
      <CrewLine
        v-for="crew in place.list"
        :key="crew.role"
        :move="move"
        :kind="place.kind"
        :crew="crew"
        full
      />
      <p v-if="!place.list.length" class="cal-hire__none">{{ place.empty }}</p>
    </div>
  </section>
</template>

<style scoped>
.cal-hire.is-waiting {
  background: color-mix(in srgb, var(--f-card), #e2ab4d 13%);
  box-shadow: 0 0 0 1px color-mix(in srgb, var(--f-card), #c98b22 45%);
}

.cal-hire .cal-title {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  justify-content: space-between;
  margin-bottom: 0.375rem;
}

.cal-hire.is-waiting .cal-title {
  font-size: 1rem;
}

.cal-hire__place + .cal-hire__place {
  padding-top: 0.625rem;
  margin-top: 0.375rem;
  border-top: 0.5px solid var(--f-line);
}

.cal-hire__where {
  display: flex;
  gap: 0.375rem;
  align-items: center;
  margin: 0;
  font-size: var(--t-sm);
  color: var(--f-ink-2);
}

.cal-hire__where > :first-child {
  flex-shrink: 0;
  width: 1rem;
  height: 1rem;
  color: var(--k);
}

.cal-hire__where b {
  flex-shrink: 0;
  font-weight: 600;
  color: var(--k);
}

.cal-hire__where span:last-child {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.cal-hire__none {
  margin: 0.25rem 0 0.125rem;
  font-size: var(--t-sm);
  color: var(--f-ink-2);
}
</style>
