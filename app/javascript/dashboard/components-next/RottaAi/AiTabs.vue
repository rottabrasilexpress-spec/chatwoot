<script setup>
// The three faces of the AI window.
defineProps({
  tabs: { type: Array, required: true },
  current: { type: String, required: true },
  // Key of the tab with something not seen yet.
  unseen: { type: String, default: '' },
});
const emit = defineEmits(['select']);
</script>

<template>
  <div class="fin-segments ai-tabs" role="tablist">
    <button
      v-for="tab in tabs"
      :key="tab.key"
      type="button"
      role="tab"
      :aria-selected="current === tab.key"
      :class="{ 'is-on': current === tab.key }"
      @click="emit('select', tab.key)"
    >
      {{ tab.label }}
      <i v-if="tab.key === unseen" class="ai-dot" />
    </button>
  </div>
</template>

<style scoped>
.ai-tabs {
  min-width: 0;
}

.ai-tabs button {
  position: relative;
  flex: 1 0 auto;
  padding-inline: 0.75rem;
}

.ai-dot {
  position: absolute;
  top: 0.25rem;
  right: 0.25rem;
  width: 0.4375rem;
  height: 0.4375rem;
  background: #d5483e;
  border-radius: 999px;
}
</style>
