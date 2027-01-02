<script setup>
import { onMounted } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';

// Short things to keep: an icon, a name and a line. Nothing to do on it.
defineProps({
  facts: { type: Array, required: true },
  ordered: { type: Boolean, default: false },
});
const emit = defineEmits(['ready']);
onMounted(() => emit('ready'));
</script>

<template>
  <component :is="ordered ? 'ol' : 'ul'" class="tf">
    <li v-for="[icon, name, text] in facts" :key="name">
      <span aria-hidden="true"><Icon :icon="icon" /></span>
      <div>
        <b>{{ name }}</b>
        <p>{{ text }}</p>
      </div>
    </li>
  </component>
</template>

<style scoped>
.tf {
  padding: 0;
  margin: 0;
  list-style: none;
}

.tf li {
  display: flex;
  gap: 1rem;
  padding: 0.9375rem 0;
  border-bottom: 0.5px solid var(--f-line);
}

.tf li:last-child {
  border-bottom: 0;
}

.tf li > span {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 2.5rem;
  height: 2.5rem;
  font-size: 1.1875rem;
  color: var(--f-accent);
  background: var(--f-accent-soft);
  border-radius: 0.75rem;
}

.tf b {
  font-size: 1.0625rem;
  font-weight: 650;
  color: var(--f-ink);
}

.tf p {
  max-width: 62ch;
  margin: 0.125rem 0 0;
  font-size: 1rem;
  line-height: 1.5;
}
</style>
