<script setup>
import { computed } from 'vue';
import {
  isPending,
  openTraining,
  training,
} from 'dashboard/helper/rottaTraining';

// "Integração", at the end of the menu of who answers customers: goes on from
// where it stopped, or shows it again.
defineProps({ isCollapsed: { type: Boolean, default: false } });
const emit = defineEmits(['opened']);
const label = computed(() =>
  isPending() ? 'Integração, continuar' : 'Integração'
);
const open = () => {
  openTraining();
  emit('opened');
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <button
    v-if="training.state"
    type="button"
    class="rotta-training-trigger"
    :class="{ 'is-collapsed': isCollapsed }"
    :title="label"
    :aria-label="label"
    aria-haspopup="dialog"
    data-testid="rotta-training-trigger"
    @click="open"
  >
    <span
      class="i-lucide-graduation-cap size-4 flex-shrink-0"
      aria-hidden="true"
    />
    <span v-if="!isCollapsed" class="flex-1 min-w-0 truncate text-start">
      Integração
    </span>
    <i v-if="!isCollapsed && isPending()">Continuar</i>
  </button>
</template>

<style scoped lang="scss">
.rotta-training-trigger {
  position: relative;
  display: flex;
  gap: 0.625rem;
  align-items: center;
  width: 100%;
  min-width: 0;
  height: 2.125rem;
  padding: 0 0.5rem;
  font-size: 0.875rem;
  color: rgb(var(--slate-11));
  border-radius: 0.625rem;
  transition:
    color 120ms ease,
    background-color 120ms ease;

  &:active {
    background: var(--mac-press);
  }

  &:focus-visible {
    outline: 2px solid rgb(var(--brand));
    outline-offset: 1px;
  }

  &.is-collapsed {
    justify-content: center;
    width: 2.5rem;
    height: 2.5rem;
    padding: 0;
  }

  i {
    display: grid;
    place-items: center;
    height: 1.125rem;
    padding: 0 0.5rem;
    font-size: 0.6875rem;
    font-style: normal;
    font-weight: 700;
    color: #fff;
    background: var(--rotta-accent-bottom, #a45730);
    border-radius: 999px;
  }
}

/* Room for the finger, like the rows of Settings on iPhone. */
@media (max-width: 767px), (pointer: coarse) {
  .rotta-training-trigger:not(.is-collapsed) {
    height: 44px;
  }
}

@media (hover: hover) {
  .rotta-training-trigger:hover {
    color: rgb(var(--slate-12));
    background: var(--mac-hover);
  }
}
</style>
