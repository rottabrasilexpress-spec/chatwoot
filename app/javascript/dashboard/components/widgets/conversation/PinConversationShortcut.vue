<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
import { computed, ref } from 'vue';
import { useStore } from 'vuex';
import { useAlert } from 'dashboard/composables';
import Button from 'dashboard/components-next/button/Button.vue';

const store = useStore();
const isSaving = ref(false);
const currentChat = computed(() => store.getters.getSelectedChat || {});
const conversationId = computed(() => currentChat.value.id);
const isPinned = computed(() => {
  const value = currentChat.value.custom_attributes?.rotta_pinned;
  return value === true || value === 1 || value === 'true' || value === '1';
});

const togglePin = async () => {
  if (!conversationId.value || isSaving.value) return;

  const wasPinned = isPinned.value;
  isSaving.value = true;
  try {
    await store.dispatch('updateCustomAttributes', {
      conversationId: conversationId.value,
      customAttributes: { rotta_pinned: !wasPinned },
    });
    useAlert(wasPinned ? 'Conversa desafixada.' : 'Conversa fixada.');
  } catch (error) {
    useAlert(
      'Não foi possível atualizar a fixação da conversa. Tente novamente.'
    );
  } finally {
    isSaving.value = false;
  }
};
</script>

<template>
  <Button
    v-tooltip="isPinned ? 'Desafixar conversa' : 'Fixar conversa'"
    size="sm"
    variant="ghost"
    color="slate"
    :icon="isPinned ? 'i-ph-push-pin-slash-fill' : 'i-ph-push-pin-fill'"
    :label="isPinned ? 'Desafixar' : 'Fixar'"
    class="rotta-toolbar-btn rotta-pin-shortcut rounded-md"
    :class="{ 'rotta-pin-shortcut--active': isPinned }"
    :is-loading="isSaving"
    :aria-pressed="isPinned"
    @click="togglePin"
  />
</template>

<style scoped>
.rotta-pin-shortcut--active.rotta-pin-shortcut--active {
  color: rgb(var(--brand));
  background: rgb(var(--brand) / 0.12);
  box-shadow: inset 0 0 0 0.5px rgb(var(--brand) / 0.35);
}

@media (max-width: 640px) {
  .rotta-pin-shortcut :deep(button) {
    padding-inline: 0.5rem;
  }
}
</style>
