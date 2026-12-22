<script setup>
import { onBeforeUnmount, ref } from 'vue';

// Asks once more in place: the first click only arms it, for a few seconds.
defineProps({
  label: { type: String, required: true },
  sure: { type: String, default: 'Confirmar?' },
  icon: { type: String, default: '' },
  disabled: { type: Boolean, default: false },
});
const emit = defineEmits(['confirm']);

const ARMED_MS = 4000;
// A double click must not count as the confirmation.
const GUARD_MS = 350;
const armed = ref(false);
let armedAt = 0;
let timer = null;

const disarm = () => {
  clearTimeout(timer);
  armed.value = false;
};
const press = () => {
  if (!armed.value) {
    armed.value = true;
    armedAt = Date.now();
    timer = setTimeout(disarm, ARMED_MS);
    return;
  }
  if (Date.now() - armedAt < GUARD_MS) return;
  disarm();
  emit('confirm');
};
onBeforeUnmount(disarm);
</script>

<template>
  <button
    type="button"
    class="fin-btn"
    :class="armed ? 'is-main' : 'is-plain'"
    :disabled="disabled"
    @click="press"
    @blur="disarm"
  >
    <span v-if="icon && !armed" :class="icon" class="size-3.5" />
    <span aria-live="polite">{{ armed ? sure : label }}</span>
  </button>
</template>
