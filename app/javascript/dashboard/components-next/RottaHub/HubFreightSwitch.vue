<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { OnClickOutside } from '@vueuse/components';
import HubRoute from './HubRoute.vue';
import { freightCollection, freightDetail } from './hubText';

// "+1 frete": the trail shows the most recent active freight; the others of
// the same client are one click away.
const props = defineProps({
  freights: { type: Array, default: () => [] },
  selectedId: { type: String, default: '' },
});

const emit = defineEmits(['select']);
const { t } = useI18n();
const open = ref(false);
const triggerRef = ref(null);
// Opens toward the free side, so the list stays on screen when the button
// wraps to the left edge on narrow headers.
const opensToEnd = ref(true);

const toggle = () => {
  const box = triggerRef.value?.getBoundingClientRect();
  opensToEnd.value = !box || box.left + box.width / 2 > window.innerWidth / 2;
  open.value = !open.value;
};

const others = computed(() => Math.max(props.freights.length - 1, 0));
const label = computed(() =>
  others.value === 1
    ? t('ROTTA_HUB.FREIGHTS.MORE_ONE')
    : t('ROTTA_HUB.FREIGHTS.MORE', { count: others.value })
);

const choose = freightId => {
  emit('select', freightId);
  open.value = false;
};
</script>

<template>
  <OnClickOutside class="relative shrink-0" @trigger="open = false">
    <button
      ref="triggerRef"
      type="button"
      class="inline-flex min-h-8 items-center gap-1 rounded-full px-2.5 text-xs font-semibold tabular-nums text-n-slate-11 ring-1 ring-inset ring-n-weak transition-colors hover:bg-n-alpha-2 hover:text-n-slate-12 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
      :aria-expanded="open"
      aria-haspopup="listbox"
      :title="t('ROTTA_HUB.FREIGHTS.PICK')"
      @click="toggle"
      @keydown.esc="open = false"
    >
      {{ label }}
      <span
        class="i-lucide-chevron-down size-3.5 transition-transform motion-reduce:transition-none"
        :class="{ 'rotate-180': open }"
        aria-hidden="true"
      />
    </button>
    <div
      v-if="open"
      class="absolute top-full z-50 mt-2 w-72 max-w-[calc(100vw-2rem)] rounded-xl bg-n-alpha-3 p-1.5 shadow-xl ring-1 ring-n-weak backdrop-blur-[100px]"
      :class="opensToEnd ? 'end-0' : 'start-0'"
      @keydown.esc="open = false"
    >
      <p class="m-0 px-2.5 pb-1.5 pt-1 text-xs font-medium text-n-slate-11">
        {{ t('ROTTA_HUB.FREIGHTS.PICK') }}
      </p>
      <ul role="listbox" class="m-0 flex list-none flex-col gap-0.5 p-0">
        <li v-for="item in freights" :key="item.id">
          <button
            type="button"
            role="option"
            :aria-selected="item.id === selectedId"
            class="flex w-full items-center justify-between gap-3 rounded-lg px-2.5 py-2 text-start transition-colors hover:bg-n-alpha-2 focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
            :class="{ 'bg-n-alpha-2': item.id === selectedId }"
            @click="choose(item.id)"
          >
            <span class="min-w-0">
              <span
                class="block text-sm font-medium tabular-nums text-n-slate-12"
              >
                {{ freightCollection(t, item) }}
              </span>
              <span class="block truncate text-xs text-n-slate-11">
                {{ freightDetail(t, item) }}
              </span>
            </span>
            <HubRoute :freight="item" size="xs" :labels="false" />
          </button>
        </li>
      </ul>
    </div>
  </OnClickOutside>
</template>
