<script setup>
import { computed } from 'vue';
import { useI18n } from 'vue-i18n';
import { moveStops } from 'dashboard/helper/rottaRoute';

// Touch screens have no hover: the same route, in one line, on the row.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
});

const { t } = useI18n();
const stops = computed(() => moveStops({ contact: props.contact }));
const hasRoute = computed(() => stops.value.some(stop => stop.place));
</script>

<template>
  <p
    v-if="hasRoute"
    class="m-0 hidden min-w-0 flex-wrap items-center gap-x-1.5 text-xs font-medium leading-5 [@media(hover:none)]:flex"
    data-testid="move-route-line"
  >
    <template v-for="(stop, index) in stops" :key="stop.key">
      <span
        v-if="index"
        class="i-lucide-arrow-right size-3 shrink-0 text-n-slate-9 rtl:rotate-180"
        aria-hidden="true"
      />
      <span class="sr-only">
        {{
          index
            ? t('ROTTA_PICKUP.DELIVERY_SHORT')
            : t('ROTTA_PICKUP.COLLECTION_SHORT')
        }}
      </span>
      <span
        class="min-w-0 break-words"
        :class="[
          !stop.place && 'text-n-slate-10',
          stop.place && (index ? 'text-n-ruby-11' : 'text-n-teal-11'),
        ]"
      >
        {{ stop.place || t('ROTTA_PICKUP.PLACE_PENDING') }}
      </span>
    </template>
  </p>
</template>
