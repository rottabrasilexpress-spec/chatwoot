<script setup>
import { computed } from 'vue';
import { paymentMark, paymentView } from 'dashboard/helper/rottaPayments';

// Where the payments stand, in one small capsule: "1/3", "Conferir", "Pago".
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  freight: { type: Object, default: null },
  // The conversation's pickup and delivery, which the calendar shows.
  schedule: { type: Object, default: null },
  size: { type: String, default: 'md' },
  interactive: { type: Boolean, default: false },
});
const emit = defineEmits(['open']);

const mark = computed(() =>
  paymentMark(
    paymentView(props.contact, props.freight, new Date(), props.schedule)
  )
);
const ICONS = {
  paid: 'i-lucide-check',
  review: 'i-lucide-eye',
  late: 'i-lucide-clock-alert',
  today: 'i-lucide-clock',
  waiting: 'i-lucide-circle-dollar-sign',
};
</script>

<template>
  <component
    :is="interactive ? 'button' : 'span'"
    v-if="mark"
    :type="interactive ? 'button' : null"
    class="rotta-fin fin-mark"
    :class="[`is-${mark.tone}`, `is-${size}`]"
    :title="mark.label"
    :aria-label="mark.label"
    @click="interactive && emit('open')"
  >
    <span class="fin-mark__icon" :class="ICONS[mark.tone]" aria-hidden="true" />
    <span class="fin-mark__text">{{
      size === 'xs' ? mark.short || mark.text : mark.text
    }}</span>
  </component>
</template>

<style src="./tokens.css"></style>

<style scoped>
.fin-mark {
  display: inline-flex;
  flex: 0 0 auto;
  align-items: center;
  gap: 0.25rem;
  height: 1.75rem;
  padding: 0 0.625rem 0 0.45rem;
  font-size: 0.75rem;
  font-weight: 600;
  line-height: 1;
  color: var(--f-ink-2);
  white-space: nowrap;
  background: var(--f-field);
  border: 0;
  border-radius: 999px;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
}

button.fin-mark {
  transition:
    filter 150ms ease,
    transform 120ms var(--f-ease);
}

button.fin-mark:hover {
  filter: brightness(0.96);
}

button.fin-mark:active {
  transform: scale(0.97);
}

.fin-mark__icon {
  width: 0.875rem;
  height: 0.875rem;
}

.fin-mark.is-xs {
  gap: 0.125rem;
  height: 1rem;
  padding: 0 0.3rem 0 0.2rem;
  font-size: 0.625rem;
}

.fin-mark.is-xs .fin-mark__icon {
  width: 0.625rem;
  height: 0.625rem;
}

.fin-mark.is-paid {
  color: var(--f-sage);
  background: var(--f-sage-soft);
}

.fin-mark.is-review,
.fin-mark.is-today {
  color: var(--f-amber);
  background: var(--f-amber-soft);
}

.fin-mark.is-late {
  color: var(--f-brick);
  background: var(--f-brick-soft);
}
</style>
