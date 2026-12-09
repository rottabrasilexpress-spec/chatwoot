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
    ? [segment.base, segment.done, 'bg-n-teal-9']
    : [segment.base, segment.todo, 'h-0 border-dotted border-n-slate-8'];
};

const labelClass = step => {
  if (props.currentKey === step.key) return 'font-semibold text-n-slate-12';
  return step.doc.state === 'signed' ? 'text-n-slate-12' : 'text-n-slate-11';
};
</script>

<template>
  <ol
    class="m-0 flex min-w-0 list-none items-center p-0"
    :class="size === 'xs' ? 'gap-0.5' : 'gap-1'"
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
          class="flex min-h-7 items-center gap-1.5 rounded-full px-1.5 text-xs leading-none transition-colors hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-offset-1 focus-visible:outline-n-brand"
          :title="docSummary(t, step.key, step.doc)"
          :aria-label="docSummary(t, step.key, step.doc)"
          @click="emit('select', step.key)"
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
