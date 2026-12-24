<script setup>
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import {
  getLabelPresentationColor,
  getLabelPresentationTitle,
} from 'dashboard/helper/rottaLabelPresentation';
import { useStoreGetters } from 'dashboard/composables/store';

// "Clientes fechados" turning into "Finalizados". done: it already changed.
defineProps({ done: { type: Boolean, default: false } });

const getters = useStoreGetters();
const labels = computed(() => {
  const catalog = getters['labels/getLabels']?.value || [];
  return ['clientes-fechados', 'finalizados'].map(title => {
    const label = catalog.find(item => item.title === title) || { title };
    return {
      title: getLabelPresentationTitle(label),
      color: getLabelPresentationColor(label),
    };
  });
});
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <p class="cal-swap" :class="{ 'is-done': done }">
    <span class="cal-swap__label is-old">
      <i :style="{ background: labels[0].color }" />
      <span>{{ labels[0].title }}</span>
    </span>
    <Icon icon="i-lucide-arrow-right" />
    <span class="sr-only">vira</span>
    <span class="cal-swap__label is-new">
      <i :style="{ background: labels[1].color }" />
      <span>{{ labels[1].title }}</span>
    </span>
  </p>
</template>

<style scoped>
.cal-swap {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
  align-items: center;
  margin: 0;
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}

.cal-swap__label {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
  max-width: 100%;
  padding: 0.1875rem 0.5rem;
  font-weight: 550;
  color: var(--f-ink);
  background: var(--f-field);
  border-radius: 999px;
}

.cal-swap__label span {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.cal-swap i {
  flex-shrink: 0;
  width: 0.5rem;
  height: 0.5rem;
  border-radius: 999px;
}

.is-done .is-old {
  color: var(--f-ink-2);
  text-decoration: line-through;
}

.is-done .is-new {
  background: var(--f-sage-soft);
}
</style>
