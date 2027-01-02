<script setup>
import { onMounted } from 'vue';

// Who helps the person who has just arrived.
defineProps({ people: { type: Array, required: true } });
const emit = defineEmits(['ready']);
onMounted(() => emit('ready'));
</script>

<template>
  <ul class="tp">
    <li v-for="{ name, role, text } in people" :key="name">
      <span aria-hidden="true">{{ name[0] }}</span>
      <div>
        <b>{{ name }}</b>
        <small>{{ role }}</small>
        <p>{{ text }}</p>
      </div>
    </li>
  </ul>
</template>

<style scoped>
.tp {
  display: grid;
  gap: 1.5rem;
  padding: 0;
  margin: 0.5rem 0 0;
  list-style: none;
}

.tp li {
  display: flex;
  gap: 1.125rem;
}

.tp li > span {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 3.5rem;
  height: 3.5rem;
  font-size: 1.375rem;
  font-weight: 650;
  color: var(--f-accent);
  background: var(--f-accent-soft);
  border-radius: 999px;
}

.tp b {
  font-size: 1.1875rem;
  font-weight: 650;
  color: var(--f-ink);
}

.tp small {
  display: block;
  font-size: 0.875rem;
}

.tp p {
  max-width: 56ch;
  margin: 0.25rem 0 0;
  font-size: 1rem;
  line-height: 1.5;
  color: var(--f-ink);
}
</style>
