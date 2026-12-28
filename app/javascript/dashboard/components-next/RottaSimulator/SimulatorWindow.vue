<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { onBeforeUnmount, onMounted, ref, watch } from 'vue';
import RottaWindow from 'dashboard/components-next/RottaWindow/RottaWindow.vue';
import { SIMULATOR_PAGE } from './simulatorPage';

// The client's items loaded in a 3D truck. The simulator is a page of this same
// server inside a frame: it exists only while the window is open, asks for the
// list when it is ready and never writes to the profile.
const props = defineProps({
  openedAt: { type: Number, default: 0 },
  items: { type: String, default: '' },
  // Furniture that travels disassembled, one per entry.
  disassembly: { type: Array, default: () => [] },
  client: { type: String, default: '' },
});
const emit = defineEmits(['close']);
const minimized = ref(false);
const frame = ref(null);
const page = ref(null);
const ready = ref(false);

const sendItems = () => {
  if (!ready.value) return;
  page.value?.contentWindow?.postMessage(
    {
      tipo: 'rotta-simulador:cliente',
      itens: props.items,
      desmontar: [...props.disassembly],
    },
    window.location.origin
  );
};
const onMessage = event => {
  if (
    event.origin !== window.location.origin ||
    event.source !== page.value?.contentWindow ||
    event.data?.tipo !== 'rotta-simulador:pronto'
  )
    return;
  ready.value = true;
  sendItems();
};
onMounted(() => window.addEventListener('message', onMessage));

// The list being typed in the profile arrives after a pause, not at every key.
let timer = null;
watch(
  () => [props.items, ...props.disassembly].join('\n'),
  () => {
    clearTimeout(timer);
    timer = setTimeout(sendItems, 900);
  }
);
onBeforeUnmount(() => {
  clearTimeout(timer);
  window.removeEventListener('message', onMessage);
});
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
    label="Simulação da carga"
    :pill="client ? `Simulação, ${client}` : 'Simulação da carga'"
    :width="1240"
    :height="860"
    :min-width="380"
    :min-height="480"
    storage-key="rotta.simulatorFrame"
    :pill-slot="5"
    full-screen
    flush
    @close="emit('close')"
  >
    <template #center>
      <span class="sim__title">
        <strong>Simulação da carga</strong>
        <small v-if="client">{{ client }}</small>
      </span>
    </template>
    <template #pill-icon>
      <span class="i-lucide-truck size-4" />
    </template>
    <div class="sim">
      <iframe
        ref="page"
        class="sim__page"
        :src="SIMULATOR_PAGE"
        title="Itens do cliente dentro do caminhão"
      />
      <p v-if="!ready" class="sim__wait" role="status">Abrindo a simulação…</p>
    </div>
  </RottaWindow>
</template>

<style scoped>
.sim__title {
  display: flex;
  flex-direction: column;
  align-items: center;
  min-width: 0;
  line-height: 1.25;
}

.sim__title strong,
.sim__title small {
  max-width: 100%;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.sim__title strong {
  color: var(--f-ink);
  font-size: 0.9375rem;
  font-weight: 600;
}

.sim__title small {
  color: var(--f-ink-2);
  font-size: 0.75rem;
}

.sim {
  position: relative;
  height: 100%;
}

.sim__page {
  display: block;
  width: 100%;
  height: 100%;
  border: 0;
}

.sim__wait {
  position: absolute;
  inset: 0;
  display: grid;
  place-items: center;
  margin: 0;
  color: var(--f-ink-2);
  background: var(--f-paper);
  font-size: 0.875rem;
}
</style>

<!-- While the window is dragged or resized, the frame must not take the pointer. -->
<style>
.rw.is-dragging .sim__page {
  pointer-events: none;
}
</style>
