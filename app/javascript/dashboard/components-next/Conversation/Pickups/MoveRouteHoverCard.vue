<script>
// Shared by every row: once a card was open, the next row answers at once
// and without animation, so sweeping the list feels immediate.
let lastClosedAt = 0;
</script>

<script setup>
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue';
import { useEventListener } from '@vueuse/core';
import { useI18n } from 'vue-i18n';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';
import { moveStops } from 'dashboard/helper/rottaRoute';

const props = defineProps({
  // Row that opens the card while the mouse is over it.
  anchor: { type: Object, default: null },
  conversationId: { type: [Number, String], default: null },
  contact: { type: Object, default: () => ({}) },
  schedule: { type: Object, default: null },
  name: { type: String, default: '' },
  suffix: { type: String, default: '' },
});

const OPEN_DELAY = 120;
const WARM_WINDOW = 350;
const GAP = 10;
const EDGE = 8;

const { t } = useI18n();
const cardRef = ref(null);
const isOpen = ref(false);
const isInstant = ref(false);
const position = ref({ left: 0, top: 0, origin: 'left center' });
let timer = null;

const stops = computed(() =>
  moveStops({
    contact: props.contact,
    schedule: props.schedule,
    name: props.name,
    suffix: props.suffix,
  }).map(stop => ({
    ...stop,
    label:
      stop.key === 'pickup'
        ? t('ROTTA_PICKUP.COLLECTION_SHORT')
        : t('ROTTA_PICKUP.DELIVERY_SHORT'),
    dot: stop.key === 'pickup' ? 'bg-n-teal-9' : 'bg-n-ruby-9',
    tone: stop.key === 'pickup' ? 'text-n-teal-11' : 'text-n-ruby-11',
  }))
);

const close = () => {
  clearTimeout(timer);
  if (!isOpen.value) return;
  isOpen.value = false;
  lastClosedAt = Date.now();
};

const clamp = (value, size, limit) =>
  Math.max(EDGE, Math.min(value, limit - size - EDGE));

// Beside the row when there is room (the normal three-column screen),
// otherwise right below it, or above on the last rows.
const place = () => {
  const row = props.anchor?.getBoundingClientRect();
  const card = cardRef.value;
  if (!row || !card) return;
  const { offsetWidth: width, offsetHeight: height } = card;
  if (row.right + GAP + width + EDGE <= window.innerWidth) {
    position.value = {
      left: row.right + GAP,
      top: clamp(
        row.top + (row.height - height) / 2,
        height,
        window.innerHeight
      ),
      origin: 'left center',
    };
    return;
  }
  const below = row.bottom + height + EDGE <= window.innerHeight;
  position.value = {
    left: clamp(row.left + 56, width, window.innerWidth),
    top: below ? row.bottom + 4 : Math.max(EDGE, row.top - height - 4),
    origin: below ? 'top left' : 'bottom left',
  };
};

const open = async () => {
  isOpen.value = true;
  await nextTick();
  place();
};

const onEnter = event => {
  // A tap also fires pointerenter: touch screens read the route on the row.
  if (event.pointerType && event.pointerType !== 'mouse') return;
  clearTimeout(timer);
  isInstant.value = Date.now() - lastClosedAt < WARM_WINDOW;
  if (isInstant.value) open();
  else timer = setTimeout(open, OPEN_DELAY);
};

const anchorElement = () => props.anchor;
useEventListener(anchorElement, 'pointerenter', onEnter);
useEventListener(
  anchorElement,
  ['pointerleave', 'pointerdown', 'contextmenu'],
  close
);
useEventListener(window, 'scroll', close, { capture: true, passive: true });
useEventListener(window, ['blur', 'resize', 'keydown'], close);

// The list recycles its rows while scrolling.
watch(() => props.conversationId, close);
onBeforeUnmount(close);
</script>

<template>
  <TeleportWithDirection to="body">
    <Transition
      :css="!isInstant"
      enter-active-class="transition-[opacity,transform] duration-150 ease-[cubic-bezier(0.23,1,0.32,1)] motion-reduce:transition-opacity"
      enter-from-class="opacity-0 scale-[0.97] motion-reduce:scale-100"
      leave-active-class="transition-opacity duration-100 ease-out"
      leave-to-class="opacity-0"
    >
      <div
        v-if="isOpen"
        ref="cardRef"
        role="tooltip"
        data-testid="move-route-card"
        class="pointer-events-none fixed z-[9998] w-max min-w-44 max-w-[min(18rem,calc(100vw-1rem))] rounded-xl border border-n-strong bg-n-solid-1 px-3.5 py-3 shadow-lg"
        :style="{
          left: `${position.left}px`,
          top: `${position.top}px`,
          transformOrigin: position.origin,
        }"
      >
        <ol class="m-0 flex list-none flex-col gap-3 p-0">
          <li
            v-for="(stop, index) in stops"
            :key="stop.key"
            class="relative flex items-start gap-2.5"
          >
            <span
              v-if="index === 0"
              class="absolute top-4 -bottom-4 w-px bg-n-slate-6 ltr:left-[4.5px] rtl:right-[4.5px]"
              aria-hidden="true"
            />
            <span
              class="relative mt-1 size-2.5 shrink-0 rounded-full ring-2 ring-n-solid-1"
              :class="stop.dot"
              aria-hidden="true"
            />
            <span class="flex min-w-0 flex-col gap-0.5">
              <span class="text-xs leading-4 tabular-nums text-n-slate-11">
                {{ stop.label }}
                {{ stop.shortDate || t('ROTTA_PICKUP.PENDING') }}
              </span>
              <span
                class="break-words text-sm font-semibold leading-5"
                :class="stop.place ? stop.tone : 'text-n-slate-10'"
              >
                {{ stop.place || t('ROTTA_PICKUP.PLACE_PENDING') }}
              </span>
            </span>
          </li>
        </ol>
      </div>
    </Transition>
  </TeleportWithDirection>
</template>
