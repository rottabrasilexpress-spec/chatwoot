<script setup>
import { computed } from 'vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import {
  KINDS,
  crewOf,
  dateRange,
  helpersText,
} from 'dashboard/helper/rottaCalendar';

// One pickup or delivery on the month: colour and drawing say which, the
// photo and the name say whose.
const props = defineProps({
  event: { type: Object, required: true },
  today: { type: String, required: true },
  selected: { type: Boolean, default: false },
  paired: { type: Boolean, default: false },
});

const kind = computed(() => KINDS[props.event.kind]);
const crew = computed(() => crewOf(props.event, props.today));
const waiting = computed(() => crew.value.state === 'pending');
const past = computed(() => props.event.last < props.today);
const title = computed(() => {
  const { move, first, last } = props.event;
  const place = move[kind.value.place];
  return [
    `${kind.value.name} de ${move.name}`,
    place && `em ${place}`,
    dateRange(first, last, props.today),
    waiting.value && `falta contratar ${helpersText(crew.value.count)}`,
  ]
    .filter(Boolean)
    .join(', ');
});
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <button
    type="button"
    class="cal-chip"
    :class="[
      `is-${event.kind}`,
      {
        'is-selected': selected,
        'is-paired': paired,
        'is-past': past,
        'opens-before': event.opensBefore,
        'goes-on': event.goesOn,
      },
    ]"
    :title="title"
    :aria-label="title"
    :aria-pressed="selected"
  >
    <Icon :icon="kind.icon" class="cal-chip__icon" />
    <Avatar
      :name="event.move.name"
      :src="event.move.photo || ''"
      :size="18"
      rounded-full
      class="cal-chip__photo"
    />
    <span class="cal-chip__name">{{ event.move.name }}</span>
    <span v-if="waiting" class="cal-chip__crew">{{ crew.count }}</span>
  </button>
</template>

<style scoped>
.cal-chip {
  position: relative;
  display: flex;
  gap: 0.1875rem;
  align-items: center;
  min-width: 0;
  height: 1.5rem;
  padding: 0 0.1875rem 0 0.25rem;
  margin: 0 0.1875rem;
  overflow: hidden;
  color: var(--k);
  text-align: left;
  touch-action: manipulation;
  user-select: none;
  background: var(--k-soft);
  border: 0;
  border-radius: 0.4375rem;
  transition:
    background-color 140ms ease,
    box-shadow 140ms ease,
    opacity 140ms ease;
}

.cal-chip__icon {
  flex-shrink: 0;
  width: 0.875rem;
  height: 0.875rem;
}

.cal-chip__photo {
  flex-shrink: 0;
}

.cal-chip__name {
  flex: 1;
  min-width: 0;
  overflow: hidden;
  font-size: 0.75rem;
  font-weight: 600;
  line-height: 1.5rem;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.cal-chip__crew {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  min-width: 1.0625rem;
  height: 1.0625rem;
  padding: 0 0.1875rem;
  font-size: 0.6875rem;
  font-weight: 700;
  color: #3d2703;
  background: var(--f-amber-fill);
  border-radius: 999px;
}

.cal-chip.is-past {
  opacity: 0.68;
}

.cal-chip.is-paired {
  box-shadow: inset 0 0 0 1.5px var(--k);
  opacity: 1;
}

.cal-chip.is-selected {
  color: #fff;
  background: var(--k-fill);
  box-shadow: 0 1px 3px rgb(0 0 0 / 0.22);
  opacity: 1;
}

.cal-chip.opens-before {
  margin-left: 0;
  border-top-left-radius: 0;
  border-bottom-left-radius: 0;
}

.cal-chip.goes-on {
  margin-right: 0;
  border-top-right-radius: 0;
  border-bottom-right-radius: 0;
}

@media (hover: hover) and (pointer: fine) {
  .cal-chip:hover:not(.is-selected) {
    box-shadow: inset 0 0 0 1px var(--k-line);
    opacity: 1;
  }

  .cal-chip.is-paired:hover:not(.is-selected) {
    box-shadow: inset 0 0 0 1.5px var(--k);
  }
}
</style>
