<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import { openMoveDialog } from 'dashboard/helper/moveDialog';
import { canceledView, openCancelDialog } from 'dashboard/helper/moveCancel';
import {
  hubDayLabel,
  moveNumber,
  newMoveOf,
  readHubTrail,
  wasUsed,
} from 'dashboard/helper/rottaHubTrail';

// Which move of the client is on screen, the others one click away, and the
// button for a client who is moving again.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  freightId: { type: String, default: '' },
  conversationId: { type: [Number, String], default: null },
});
const emit = defineEmits(['select']);

const freights = computed(() => readHubTrail(props.contact)?.freights || []);
const freight = computed(() =>
  freights.value.find(item => item.id === props.freightId)
);
const others = computed(() =>
  freights.value.length > 1 ? [...freights.value].reverse() : []
);
const name = item => {
  const day = hubDayLabel(item.collection_date);
  return `${moveNumber(item)}º transporte${day ? `, ${day}` : ''}`;
};
const move = computed(() => newMoveOf(props.contact));
const isWaiting = computed(
  () => move.value?.canUndo && move.value.freight.id === props.freightId
);
const canceled = computed(() => canceledView(freight.value));
const askCancel = () =>
  openCancelDialog({
    contact: props.contact,
    conversationId: props.conversationId,
    freightId: props.freightId,
  });
const ask = choice =>
  openMoveDialog({
    contact: props.contact,
    conversationId: props.conversationId,
    freightId: props.freightId,
    choice,
  });
</script>

<template>
  <div v-if="freight && (others.length || wasUsed(freight))" class="move-bar">
    <div
      v-if="others.length"
      class="move-bar__list"
      role="group"
      aria-label="Transportes deste cliente"
    >
      <button
        v-for="item in others"
        :key="item.id"
        type="button"
        :class="{ 'is-on': item.id === freightId }"
        :aria-pressed="item.id === freightId"
        @click="emit('select', item.id)"
      >
        {{ name(item) }}
      </button>
    </div>
    <p v-else>
      {{ canceled ? 'O cliente desistiu desta mudança.' : 'O que mudou?' }}
    </p>
    <button
      v-if="canceled || (wasUsed(freight) && freight.status === 'active')"
      type="button"
      class="fin-btn is-plain"
      @click="askCancel"
    >
      <span class="i-lucide-ban size-4" aria-hidden="true" />
      {{ canceled ? 'Ver o cancelamento' : 'Cliente desistiu' }}
    </button>
    <button
      v-if="isWaiting"
      type="button"
      class="fin-btn is-plain"
      @click="ask('undo')"
    >
      <span class="i-lucide-undo-2 size-4" aria-hidden="true" />
      Desfazer o novo
    </button>
    <button
      v-else-if="wasUsed(freight)"
      type="button"
      class="fin-btn is-soft move-bar__new"
      @click="ask('')"
    >
      <span class="i-lucide-truck size-4" aria-hidden="true" />
      Novo transporte
    </button>
  </div>
</template>

<style scoped>
.move-bar {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem 0.75rem;
  align-items: center;
  justify-content: space-between;
  min-width: 0;
}

.move-bar p {
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.move-bar__list {
  display: flex;
  flex: 0 1 auto;
  gap: 2px;
  max-width: 100%;
  padding: 2px;
  overflow-x: auto;
  scrollbar-width: none;
  background: var(--f-field);
  border-radius: 0.625rem;
}

.move-bar__list button {
  flex: 0 0 auto;
  min-height: 1.875rem;
  padding: 0 0.75rem;
  font-size: 0.75rem;
  font-weight: 500;
  color: var(--f-ink-2);
  white-space: nowrap;
  background: transparent;
  border: 0;
  border-radius: 0.5rem;
}

.move-bar__list button.is-on {
  font-weight: 650;
  color: var(--f-ink);
  background: var(--f-card);
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 1px 3px rgb(0 0 0 / 0.12);
}

.move-bar .fin-btn {
  flex: 0 0 auto;
}

@media (max-width: 40rem), (pointer: coarse) {
  .move-bar__list button {
    min-height: 2.5rem;
  }
}
</style>
