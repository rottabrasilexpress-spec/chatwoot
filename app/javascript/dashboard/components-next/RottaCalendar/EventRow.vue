<script setup>
import { computed } from 'vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import CrewLine from './CrewLine.vue';
import { useCalendarActions } from './actions';
import {
  KINDS,
  crewOf,
  dateRange,
  doneReason,
  missingDelivery,
  unconfirmedKind,
} from 'dashboard/helper/rottaCalendar';

// A pickup or a delivery in a list: who, what, where, and who to hire. A
// finished move is crossed out.
const props = defineProps({
  event: { type: Object, required: true },
  selected: { type: Boolean, default: false },
});

const { today, open, mark, isBusy } = useCalendarActions();
const move = computed(() => props.event.move);
const kind = computed(() => KINDS[props.event.kind]);
const isPickup = computed(() => props.event.kind === 'pickup');
const place = computed(() => move.value[kind.value.place]);
const other = computed(() => {
  const { origin, destination } = move.value;
  if (isPickup.value) return destination && `Vai para ${destination}`;
  return origin && `Vem de ${origin}`;
});
const crews = computed(() =>
  props.event.done
    ? []
    : crewOf(props.event, today.value).filter(({ state }) => state !== 'past')
);
const reason = computed(() => {
  const { text, quote } = doneReason(move.value, props.event.kind);
  return quote ? `${text}: “${quote}”` : text;
});
const doubt = computed(
  () => unconfirmedKind(move.value, today.value) === props.event.kind
);
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <li
    class="cal-row"
    :class="[
      `is-${event.kind}`,
      { 'is-selected': selected, 'is-over cal-x': event.over },
    ]"
  >
    <button
      type="button"
      class="cal-row__main"
      :aria-label="`${kind.name} de ${move.name}. Ver detalhes`"
      @click="open(move.id)"
    >
      <span class="cal-row__photo">
        <Avatar
          :name="move.name"
          :src="move.photo || ''"
          :size="40"
          rounded-full
        />
        <span class="cal-tile cal-row__tile"><Icon :icon="kind.icon" /></span>
      </span>
      <span class="cal-row__text">
        <b>{{ move.name }}</b>
        <span class="cal-row__what">
          {{ kind.name }}<template v-if="place"> em {{ place }}</template>
        </span>
        <span v-if="other" class="cal-row__other">{{ other }}</span>
        <span v-if="event.first !== event.last" class="cal-row__other">
          Entre {{ dateRange(event.first, event.last, today) }}
        </span>
        <span
          v-if="event.done"
          class="cal-pill is-green cal-row__done"
          :title="reason"
        >
          <Icon icon="i-lucide-check" />{{ kind.done }}
        </span>
        <span v-if="isPickup && missingDelivery(move)" class="cal-row__missing">
          Sem data de entrega
        </span>
      </span>
      <Icon icon="i-lucide-chevron-right" class="cal-row__go" />
    </button>
    <CrewLine
      v-for="crew in crews"
      :key="crew.role"
      :move="move"
      :kind="event.kind"
      :crew="crew"
      class="cal-row__crew"
    />
    <div v-if="doubt" class="cal-row__crew cal-row__doubt">
      <Icon icon="i-lucide-circle-help" />
      <b>{{ kind.name }} já foi feita?</b>
      <button
        type="button"
        class="fin-btn is-good"
        :disabled="isBusy(`done-${move.id}-${event.kind}`)"
        :aria-label="`Marcar ${move.name} como ${kind.done.toLowerCase()}`"
        @click="mark(move, event.kind, true)"
      >
        {{ kind.done }}
      </button>
    </div>
  </li>
</template>

<style scoped>
.cal-row__done {
  align-self: flex-start;
  margin-top: 0.1875rem;
}

.cal-row {
  position: relative;
  padding: 0.25rem 0;
  list-style: none;
}

.cal-row + .cal-row::before {
  position: absolute;
  top: 0;
  right: 0.75rem;
  left: 4.125rem;
  height: 0.5px;
  content: '';
  background: var(--f-line);
}

.cal-row__main {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  width: 100%;
  padding: 0.5rem 0.75rem;
  color: inherit;
  text-align: left;
  background: transparent;
  border: 0;
  border-radius: 0.75rem;
}

.cal-row__photo {
  position: relative;
  flex-shrink: 0;
  align-self: flex-start;
}

.cal-row__tile.cal-row__tile {
  position: absolute;
  right: -0.375rem;
  bottom: -0.25rem;
  width: 1.25rem;
  height: 1.25rem;
  font-size: var(--t-xs);
  border-radius: 0.375rem;
  box-shadow: 0 0 0 2px var(--f-card);
}

.cal-row__text {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0;
  font-size: var(--t-sm);
  line-height: 1.35;
  color: var(--f-ink-2);
}

.cal-row__text b {
  overflow: hidden;
  font-size: var(--t-md);
  font-weight: 600;
  color: var(--f-ink);
  text-overflow: ellipsis;
  white-space: nowrap;
}

.cal-row__what {
  font-weight: 550;
  color: var(--k);
}

.cal-row__missing {
  font-weight: 550;
  color: var(--f-amber);
}

.cal-row__go {
  flex-shrink: 0;
  width: 1rem;
  height: 1rem;
  color: var(--f-ink-3);
}

/* The icon under the photo and the words under the name. */
.cal-row__crew {
  gap: 1.4375rem;
  padding: 0 0.75rem 0.375rem 1.4375rem;
}

.cal-row__doubt {
  display: flex;
  align-items: center;
  min-height: 2rem;
  font-size: var(--t-sm);
  color: var(--f-amber);
}

.cal-row__doubt > :first-child {
  flex-shrink: 0;
  width: 1.0625rem;
  height: 1.0625rem;
}

.cal-row__doubt b {
  flex: 1;
  min-width: 0;
  font-weight: 600;
}

.cal-row__doubt .fin-btn.fin-btn {
  min-height: 1.75rem;
  padding: 0.125rem 0.6875rem;
  font-size: var(--t-xs);
}

@media (pointer: coarse) {
  .cal-row__doubt .fin-btn.fin-btn {
    min-height: 2.375rem;
    padding-inline: 0.875rem;
    font-size: var(--t-sm);
  }
}

.cal-row.is-over {
  background-color: var(--c-over);
}

.is-over .cal-row__photo {
  filter: grayscale(1);
  opacity: 0.75;
}

.is-over .cal-row__text {
  text-shadow: var(--c-halo);
}

.is-over .cal-row__text b,
.is-over .cal-row__what {
  color: var(--f-ink-2);
}

.cal-row.is-selected {
  background-color: var(--k-soft);
}

.cal-row:first-child {
  border-radius: 1rem 1rem 0 0;
}

.cal-row:last-child {
  border-radius: 0 0 1rem 1rem;
}

.cal-row:only-child {
  border-radius: 1rem;
}

@media (hover: hover) and (pointer: fine) {
  .cal-row:not(.is-selected) .cal-row__main:hover {
    background: var(--f-field);
  }
}
</style>
