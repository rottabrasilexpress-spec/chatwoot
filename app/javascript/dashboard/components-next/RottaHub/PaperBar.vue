<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, ref, watch } from 'vue';
import { useStore } from 'vuex';
import { useAlert } from 'dashboard/composables';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { clientPaper, openContract } from 'dashboard/helper/clientPaper';
import { firstNameOf, waitingPerson } from 'dashboard/helper/rottaPersonNeeded';

// Above the message field: the client sent his document and the contract is
// already filled in. While "Precisa de uma pessoa" is there, the same button is
// on that bar, so there is never more than one.
const props = defineProps({
  conversation: { type: Object, required: true },
  name: { type: String, default: '' },
});
const store = useStore();
const contact = computed(() => {
  const sender = props.conversation.meta?.sender;
  const saved = sender && store.getters['contacts/getContact']?.(sender.id);
  return saved?.id ? saved : sender;
});
const hidden = ref(false);
watch(
  () => props.conversation.id,
  () => {
    hidden.value = false;
  }
);
const paper = computed(() =>
  hidden.value || waitingPerson(props.conversation)
    ? null
    : clientPaper(props.conversation, contact.value)
);
const open = () =>
  openContract({
    conversationId: props.conversation.id,
    contact: contact.value,
    messageId: paper.value.messageIds.at(-1),
  });
const dismiss = async () => {
  hidden.value = true;
  try {
    await RottaHubAPI.documents(contact.value.id, {
      op: 'paper_done',
      conversation_id: props.conversation.id,
    });
  } catch {
    hidden.value = false;
    useAlert('Não consegui tirar o aviso. Tente de novo.');
  }
};
</script>

<template>
  <section v-if="paper" class="paper-bar" aria-label="Documento do cliente">
    <span class="i-lucide-id-card paper-bar__icon" aria-hidden="true" />
    <p aria-live="polite">
      <b>{{ firstNameOf(name) || 'O cliente' }} enviou {{ paper.name }}</b>
      <span>Os dados já foram lidos para o contrato.</span>
    </p>
    <button type="button" class="paper-bar__main" @click="open">
      <span class="i-lucide-file-signature size-4" aria-hidden="true" />
      Fazer contrato
    </button>
    <button
      type="button"
      class="paper-bar__close"
      aria-label="Tirar este aviso"
      title="Tirar este aviso"
      @click="dismiss"
    >
      <span class="i-lucide-x size-4" aria-hidden="true" />
    </button>
  </section>
</template>

<style scoped>
/* Same place and size as "Precisa de uma pessoa" (PersonBar.vue). */
.paper-bar {
  position: relative;
  z-index: 11;
  display: flex;
  gap: 0.5rem;
  align-items: center;
  min-height: 2.5rem;
  padding: 0.25rem 0.375rem 0.25rem 0.875rem;
  margin: 0.5rem 0.75rem 0.75rem;
  color: rgb(var(--slate-12));
  background: rgb(var(--brand) / 0.1);
  border-radius: 0.875rem;
}

.paper-bar__icon {
  flex-shrink: 0;
  width: 1.1875rem;
  height: 1.1875rem;
  color: rgb(var(--brand));
}

.dark .paper-bar__icon {
  color: rgb(var(--slate-12));
}

.paper-bar p {
  display: flex;
  flex: 1;
  gap: 0.5rem;
  min-width: 0;
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.25rem;
}

.paper-bar p > * {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.paper-bar b {
  flex-shrink: 0;
  max-width: 100%;
  font-weight: 600;
}

.paper-bar p > span {
  min-width: 0;
  color: rgb(var(--slate-11));
}

.paper-bar button {
  display: inline-flex;
  flex-shrink: 0;
  gap: 0.375rem;
  align-items: center;
  justify-content: center;
  min-height: 1.875rem;
  font-size: 0.8125rem;
  font-weight: 550;
  white-space: nowrap;
  border-radius: 999px;
  transition: transform 140ms cubic-bezier(0.23, 1, 0.32, 1);
}

.paper-bar button:active {
  transform: scale(0.97);
}

.paper-bar button:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 1px;
}

.paper-bar__main {
  padding: 0.25rem 0.75rem;
  color: #fff;
  background: rgb(var(--brand));
}

.paper-bar__close {
  width: 1.875rem;
  color: rgb(var(--slate-11));
}

@media (max-width: 767px) {
  .paper-bar {
    margin: 0.375rem 0.5rem 0.75rem;
  }

  .paper-bar p > span {
    display: none;
  }

  .paper-bar b {
    flex-shrink: 1;
    white-space: normal;
  }

  .paper-bar button {
    min-height: 2.75rem;
  }

  .paper-bar__close {
    width: 2.75rem;
  }
}

@media (prefers-reduced-motion: reduce) {
  .paper-bar button {
    transition: none;
  }
}
</style>

<style>
body:has(.paper-bar) .rw-pill {
  margin-bottom: 3.25rem;
}
</style>
