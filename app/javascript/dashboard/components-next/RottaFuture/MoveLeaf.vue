<script setup>
import { computed } from 'vue';
import { moveLeaf } from 'dashboard/helper/rottaFutureMove';

// The date as a calendar leaf: the day when it is known, the month otherwise.
const props = defineProps({
  date: { type: String, default: '' },
  precision: { type: String, default: 'none' },
});
const leaf = computed(() => moveLeaf(props));
</script>

<template>
  <span
    class="fm-leaf"
    :class="{
      'is-month': precision === 'month',
      'is-empty': !date || precision === 'none',
    }"
    aria-hidden="true"
  >
    <span class="fm-leaf__top">{{ leaf.top }}</span>
    <span class="fm-leaf__main">{{ leaf.main }}</span>
  </span>
</template>
