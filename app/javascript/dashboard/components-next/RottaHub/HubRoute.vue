<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import HubSeal from './HubSeal.vue';
import { docName, docSummary } from './hubText';
import { hubSegmentDone, hubSteps } from 'dashboard/helper/rottaHubTrail';

// Contrato → OS → Inventário drawn as a route: a segment turns solid once
// the stop before it is signed.
const props = defineProps({
  freight: { type: Object, default: null },
  size: {
    type: String,
    default: 'md',
    validator: value => ['xs', 'sm', 'md'].includes(value),
  },
  labels: { type: Boolean, default: true },
  interactive: { type: Boolean, default: false },
  currentKey: { type: String, default: '' },
});

const emit = defineEmits(['select']);
const { t } = useI18n();

const steps = computed(() => hubSteps(props.freight));

const SEGMENTS = {
  xs: { base: 'w-1.5', done: 'h-px', todo: 'border-t' },
  sm: { base: 'w-3', done: 'h-0.5', todo: 'border-t-2' },
  md: { base: 'w-3 sm:w-4', done: 'h-0.5', todo: 'border-t-2' },
};

const segmentClass = index => {
  const segment = SEGMENTS[props.size];
  return hubSegmentDone(steps.value, index)
    ? [segment.base, segment.done, 'rotta-route__link is-done']
    : [segment.base, segment.todo, 'h-0 border-dotted border-n-slate-8'];
};

const labelClass = step => {
  if (props.currentKey === step.key) return 'font-semibold text-n-slate-12';
  return step.doc.state === 'signed' ? 'text-n-slate-12' : 'text-n-slate-11';
};
</script>

<template>
  <ol
    class="rotta-route m-0 flex min-w-0 list-none items-center p-0"
    :class="[size === 'xs' ? 'gap-0.5' : 'gap-1', { 'is-capsule': labels }]"
  >
    <template v-for="(step, index) in steps" :key="step.key">
      <li
        v-if="index"
        aria-hidden="true"
        class="shrink-0 rounded-full"
        :class="segmentClass(index)"
      />
      <li class="flex shrink-0">
        <button
          v-if="interactive"
          type="button"
          class="rotta-route__step flex min-h-7 items-center gap-1.5 rounded-full px-1.5 text-xs leading-none focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-1 focus-visible:outline-n-brand"
          :class="{ 'is-current': currentKey === step.key }"
          :aria-current="currentKey === step.key ? 'step' : null"
          :data-state="step.doc.state"
          :title="docSummary(t, step.key, step.doc)"
          :aria-label="docSummary(t, step.key, step.doc)"
          @click="emit('select', step.key)"
        >
          <HubSeal
            :state="step.doc.state"
            :size="size"
            :current="!labels && currentKey === step.key"
          />
          <span
            v-if="labels"
            class="whitespace-nowrap font-medium"
            :class="labelClass(step)"
          >
            {{ docName(t, step.key) }}
          </span>
        </button>
        <span
          v-else
          class="flex items-center gap-1.5 text-xs leading-none"
          :title="docSummary(t, step.key, step.doc)"
        >
          <HubSeal
            :state="step.doc.state"
            :size="size"
            :current="currentKey === step.key"
          />
          <span
            v-if="labels"
            class="whitespace-nowrap font-medium"
            :class="labelClass(step)"
          >
            {{ docName(t, step.key) }}
          </span>
          <span v-else class="sr-only">
            {{ docSummary(t, step.key, step.doc) }}
          </span>
        </span>
      </li>
    </template>
  </ol>
</template>

<style scoped>
/* With labels the route sits in one glass capsule, like a macOS segmented
   control; each finished step is lit with a soft green wash. */
.rotta-route.is-capsule {
  padding: 0.1875rem;
  background: rgb(var(--slate-12) / 0.04);
  border-radius: 999px;
  box-shadow:
    inset 0 0 0 0.5px rgb(var(--slate-12) / 0.12),
    inset 0 1px 0 rgb(255 255 255 / 0.4);
}

.rotta-route__step {
  padding-inline: 0.375rem 0.625rem;
  transition:
    background-color 160ms cubic-bezier(0.23, 1, 0.32, 1),
    transform 120ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rotta-route__step:hover {
  background: rgb(var(--slate-12) / 0.06);
}

.rotta-route__step:active {
  transform: scale(0.97);
}

.rotta-route__step[data-state='signed'] {
  background: rgb(var(--teal-9) / 0.12);
  box-shadow: inset 0 0 0 0.5px rgb(var(--teal-9) / 0.28);
}

/* The document on screen: a raised segment, like the selected one of a macOS
   segmented control (the ring around the seal ran into the label). */
.rotta-route__step.is-current,
.rotta-route__step.is-current:hover {
  background: rgb(var(--solid-1));
  box-shadow:
    0 0 0 0.5px rgb(var(--slate-12) / 0.1),
    0 1px 3px rgb(0 0 0 / 0.16);
}

:global(.dark .rotta-route__step.is-current),
:global(.dark .rotta-route__step.is-current:hover) {
  background: rgb(255 255 255 / 0.14);
}

.rotta-route__link.is-done {
  background: linear-gradient(90deg, #55b384, #3b9367);
  border-radius: 999px;
}

@media (prefers-reduced-motion: reduce) {
  .rotta-route__step {
    transition: none;
  }
}
</style>
