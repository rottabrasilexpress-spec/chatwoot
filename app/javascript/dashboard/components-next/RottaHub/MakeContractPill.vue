<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import { useStore } from 'vuex';
import { clientPaper, openContract } from 'dashboard/helper/clientPaper';

// Under the client's document in the conversation: one click opens the
// contract with it already read.
const props = defineProps({
  messageId: { type: Number, required: true },
  conversationId: { type: [Number, String], default: null },
});
const store = useStore();
const chat = computed(() => {
  const open = store.getters.getSelectedChat;
  return open?.id === Number(props.conversationId) ? open : null;
});
const contact = computed(() => {
  const sender = chat.value?.meta?.sender;
  const saved = sender && store.getters['contacts/getContact']?.(sender.id);
  return saved?.id ? saved : sender;
});
const isPaper = computed(() =>
  Boolean(
    clientPaper(chat.value, contact.value)?.messageIds.includes(props.messageId)
  )
);
const open = () =>
  openContract({
    conversationId: chat.value.id,
    contact: contact.value,
    messageId: props.messageId,
  });
</script>

<template>
  <button
    v-if="isPaper"
    type="button"
    class="contract-pill skip-context-menu"
    @click.stop="open"
  >
    <span class="i-lucide-file-signature size-4" aria-hidden="true" />
    Fazer contrato
  </button>
</template>

<style scoped>
.contract-pill {
  display: flex;
  gap: 0.375rem;
  align-items: center;
  justify-content: center;
  width: 100%;
  min-height: 2.25rem;
  padding: 0.375rem 0.875rem;
  margin-top: 0.25rem;
  font-size: 0.8125rem;
  font-weight: 600;
  color: #fff;
  white-space: nowrap;
  background: rgb(var(--brand));
  border-radius: 0.875rem;
  transition: transform 140ms cubic-bezier(0.23, 1, 0.32, 1);
}

.contract-pill:active {
  transform: scale(0.98);
}

.contract-pill:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

@media (max-width: 767px) {
  .contract-pill {
    min-height: 2.75rem;
  }
}

@media (prefers-reduced-motion: reduce) {
  .contract-pill {
    transition: none;
  }
}
</style>
