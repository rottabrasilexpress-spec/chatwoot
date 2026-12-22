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
  paid: 'i-lucide-check',
  reopened: 'i-lucide-undo-2',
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
  signed: 'rotta-seal--signed text-white',
  partial: 'rotta-seal--partial text-white',
  waiting: 'rotta-seal--waiting text-n-amber-11',
  alert: 'rotta-seal--alert text-white',
  idle: 'rotta-seal--idle text-n-slate-10',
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
      stamped ? 'scale-125 ring-4 ring-n-teal-9/30' : 'scale-100',
      current && !stamped
        ? 'ring-2 ring-n-brand ring-offset-2 ring-offset-n-solid-1'
        : '',
    ]"
    aria-hidden="true"
  >
    <span v-if="tone === 'partial'" class="rotta-seal__half" />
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

<style scoped>
/* Seals read like macOS status glyphs: a lit, slightly domed disc when the
   step is done, a quiet hollow ring while it waits. */
.rotta-seal--signed,
.rotta-seal--partial {
  background: linear-gradient(180deg, #55b384 0%, #3b9367 100%);
  border-color: #3b9367;
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.35),
    0 1px 2px rgb(31 92 62 / 0.35);
}

.rotta-seal--partial {
  background: rgb(var(--solid-1));
}

.rotta-seal__half {
  position: absolute;
  inset-block: 0;
  inset-inline-start: 0;
  width: 50%;
  background: linear-gradient(180deg, #55b384, #3b9367);
}

.rotta-seal--waiting {
  background: rgb(var(--amber-3));
  border-color: rgb(var(--amber-9));
}

.rotta-seal--alert {
  background: linear-gradient(180deg, #d9675e, #bf4a42);
  border-color: #bf4a42;
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.3);
}

.rotta-seal--idle {
  background: rgb(var(--slate-12) / 0.03);
  border-style: dashed;
  border-color: rgb(var(--slate-9) / 0.7);
}
</style>
