<script setup>
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { personNeeded } from 'dashboard/helper/rottaPersonNeeded';
import './person.css';

// On the card of the conversation list, while nobody answered the client.
const props = defineProps({
  conversation: { type: Object, required: true },
});
const person = computed(() => personNeeded(props.conversation));
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div v-if="person" class="rotta-person person-chip">
    <Icon icon="i-lucide-bell" class="person-chip__bell" aria-hidden="true" />
    <span class="person-chip__text">
      <b>Precisa de uma pessoa</b>
      <small v-if="person.why" :title="person.why">{{ person.why }}</small>
    </span>
  </div>
</template>

<style scoped>
.person-chip {
  display: inline-flex;
  gap: 0.375rem;
  align-items: flex-start;
  width: fit-content;
  max-width: 100%;
  padding: 0.25rem 0.625rem 0.25rem 0.4375rem;
  font-size: 0.75rem;
  line-height: 1rem;
  background: var(--p-soft);
  border-radius: 0.5625rem;
}

.person-chip__bell {
  flex-shrink: 0;
  width: 0.875rem;
  height: 0.875rem;
  margin-top: 0.0625rem;
  color: var(--p-ink);
}

.person-chip__text {
  min-width: 0;
}

.person-chip b {
  display: block;
  font-weight: 600;
  color: var(--p-ink);
}

.person-chip small {
  display: -webkit-box;
  overflow: hidden;
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
  font-size: inherit;
  line-height: inherit;
  color: var(--p-text);
  overflow-wrap: anywhere;
}

@media (max-width: 767px) {
  .person-chip {
    font-size: 0.8125rem;
    line-height: 1.125rem;
    border-radius: 0.75rem;
  }
}
</style>
