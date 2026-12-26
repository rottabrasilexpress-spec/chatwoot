<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { ref, watch } from 'vue';
import RottaWindow from 'dashboard/components-next/RottaWindow/RottaWindow.vue';
import { LARGE_WINDOW } from 'dashboard/composables/useFloatingWindow';
import DriverOffer from './DriverOffer.vue';

// The freight for the driver in a window of its own, over the client's profile.
// The values typed here are fields of that profile and are saved with it.
const props = defineProps({
  openedAt: { type: Number, default: 0 },
  profile: { type: Object, required: true },
  client: { type: String, default: '' },
  signedTotal: { type: Number, default: null },
  schedule: { type: Object, default: null },
  cubage: { type: Number, default: null },
  dirty: { type: Boolean, default: false },
  saving: { type: Boolean, default: false },
});
const emit = defineEmits(['close', 'save', 'typed']);
const driverValue = defineModel('driverValue', { type: String, default: '' });
const helpersValue = defineModel('helpersValue', { type: String, default: '' });
const minimized = ref(false);
const frame = ref(null);
watch(
  () => props.openedAt,
  () => {
    minimized.value = false;
    frame.value?.focus();
  }
);
</script>

<template>
  <RottaWindow
    ref="frame"
    v-model:minimized="minimized"
    label="Frete para o motorista"
    :pill="client ? `Motorista, ${client}` : 'Frete para o motorista'"
    :width="LARGE_WINDOW.width"
    :height="LARGE_WINDOW.height"
    :min-width="380"
    :min-height="420"
    storage-key="rotta.driverOfferFrame"
    :start-key="LARGE_WINDOW.startKey"
    :pill-slot="2"
    flush
    @close="emit('close')"
  >
    <template #center>
      <span class="dow__title">
        <strong>Frete para o motorista</strong>
        <small v-if="client">{{ client }}</small>
      </span>
    </template>
    <template #actions>
      <button
        type="button"
        class="dow__save"
        :disabled="!dirty || saving"
        @click="emit('save')"
      >
        <span
          :class="dirty ? 'i-lucide-save' : 'i-lucide-check'"
          class="size-4"
          aria-hidden="true"
        />
        {{ saving ? 'Salvando…' : dirty ? 'Salvar valores' : 'Valores salvos' }}
      </button>
    </template>
    <template #pill-icon>
      <span class="i-lucide-truck size-4" />
    </template>
    <DriverOffer
      v-model:driver-value="driverValue"
      v-model:helpers-value="helpersValue"
      :profile="profile"
      :signed-total="signedTotal"
      :schedule="schedule"
      :cubage="cubage"
      @input="emit('typed')"
    />
  </RottaWindow>
</template>

<style scoped>
.dow__title {
  display: flex;
  flex-direction: column;
  align-items: center;
  min-width: 0;
  line-height: 1.25;
}

.dow__title strong,
.dow__title small {
  max-width: 100%;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.dow__title strong {
  color: var(--f-ink);
  font-size: 0.9375rem;
  font-weight: 600;
}

.dow__title small {
  color: var(--f-ink-2);
  font-size: 0.75rem;
}

.dow__save {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
  justify-content: center;
  height: 2.125rem;
  padding: 0 0.875rem;
  color: var(--f-accent);
  background: var(--f-accent-soft);
  border: 0;
  border-radius: 999px;
  font-size: 0.8125rem;
  font-weight: 600;
  cursor: pointer;
}

.dow__save:disabled {
  color: var(--f-ink-2);
  background: transparent;
  cursor: default;
}

.dow__save:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

@media (max-width: 720px) {
  .dow__save {
    height: 2.75rem;
  }
}
</style>
