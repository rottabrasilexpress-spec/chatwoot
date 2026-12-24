<script setup>
import Icon from 'dashboard/components-next/icon/Icon.vue';

// One subject in the corner of the screen: a header that opens and closes it,
// like the grouped notifications of macOS and iOS.
defineProps({
  title: { type: String, required: true },
  subtitle: { type: String, default: '' },
  label: { type: String, required: true },
  open: { type: Boolean, default: false },
});
defineEmits(['toggle']);
</script>

<template>
  <section class="cal-notice" :class="{ 'is-open': open }" :aria-label="label">
    <button
      type="button"
      class="cal-notice__top cal-notice__toggle"
      :aria-expanded="open"
      @click="$emit('toggle')"
    >
      <span class="cal-notice__app"><slot name="icon" /></span>
      <span class="cal-notice__text">
        <b>{{ title }}</b>
        <span v-if="subtitle" class="cal-notice__sub">{{ subtitle }}</span>
      </span>
      <Icon
        :icon="open ? 'i-lucide-chevron-up' : 'i-lucide-chevron-down'"
        class="cal-notice__chevron"
      />
    </button>
    <slot v-if="open" />
  </section>
</template>
