<script setup>
import { computed, onBeforeUnmount, ref, watch } from 'vue';
import { hubTone } from 'dashboard/helper/rottaHubTrail';

// One stop of the signature route. A signature that arrives while the
// conversation is open lands with a short stamp, so the change is noticed.
const props = defineProps({
  state: { type: String, default: 'missing' },
  size: {
    type: String,
    default: 'md',
    validator: value => ['xs', 'sm', 'md', 'lg'].includes(value),
  },
  current: { type: Boolean, default: false },
});

const ICONS = {
  signed: 'i-lucide-check',
  sending: 'i-lucide-loader-circle',
  sent: 'i-lucide-send',
  viewed: 'i-lucide-eye',
  refused: 'i-lucide-x',
  expired: 'i-lucide-timer-off',
  failed: 'i-lucide-triangle-alert',
  canceled: 'i-lucide-minus',
  archived: 'i-lucide-archive',
};

const SIZES = {
  xs: { seal: 'size-2.5 border', icon: '' },
  sm: { seal: 'size-4 border-[1.5px]', icon: 'size-2.5' },
  md: { seal: 'size-5 border-2', icon: 'size-3' },
  lg: { seal: 'size-9 border-2', icon: 'size-4' },
};

const TONE_CLASSES = {
  signed: 'border-n-teal-9 bg-n-teal-9 text-white',
  partial: 'border-n-teal-9 bg-n-solid-1 text-white',
  waiting: 'border-n-amber-9 bg-n-amber-3 text-n-amber-11',
  alert: 'border-n-ruby-9 bg-n-ruby-9 text-white',
  idle: 'border-dashed border-n-slate-8 bg-transparent text-n-slate-10',
};

const tone = computed(() => hubTone(props.state));
const icon = computed(() =>
  props.size === 'xs' ? '' : ICONS[props.state] || ''
);
const stamped = ref(false);
let stampTimer = null;

watch(
  () => props.state,
  (next, previous) => {
    if (next !== 'signed' || !previous || previous === 'signed') return;
    stamped.value = true;
    clearTimeout(stampTimer);
    stampTimer = setTimeout(() => {
      stamped.value = false;
    }, 900);
  }
);

onBeforeUnmount(() => clearTimeout(stampTimer));
</script>

<template>
  <span
    class="relative grid shrink-0 place-items-center overflow-hidden rounded-full transition-[transform,box-shadow] duration-700 ease-out motion-reduce:transition-none"
    :class="[
      SIZES[size].seal,
      TONE_CLASSES[tone],
      size === 'xs' && tone === 'idle' ? '!border-solid' : '',
      stamped ? 'scale-125 ring-4 ring-n-teal-9/30' : 'scale-100',
      current && !stamped
        ? 'ring-2 ring-n-brand ring-offset-2 ring-offset-n-solid-1'
        : '',
    ]"
    aria-hidden="true"
  >
    <span
      v-if="tone === 'partial'"
      class="absolute inset-y-0 start-0 w-1/2 bg-n-teal-9"
    />
    <span
      v-if="icon"
      class="relative"
      :class="[
        icon,
        SIZES[size].icon,
        state === 'sending' ? 'motion-safe:animate-spin' : '',
      ]"
    />
  </span>
</template>
