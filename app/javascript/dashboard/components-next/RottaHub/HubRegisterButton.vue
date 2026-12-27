<script setup>
import { useI18n } from 'vue-i18n';
import { useStore } from 'vuex';
import { useAlert } from 'dashboard/composables';
import Button from 'dashboard/components-next/button/Button.vue';
import { openDocMaker } from 'dashboard/helper/docMaker';

// A client without a freight on the hub: the contract window registers the
// client with what the conversation says and sends the contract.
const props = defineProps({
  conversationId: { type: [Number, String], required: true },
  size: { type: String, default: 'sm' },
});

const { t } = useI18n();
const store = useStore();

const register = () => {
  const chat = store.getters.getConversationById(Number(props.conversationId));
  const opened = openDocMaker({
    type: 'contract',
    contact: chat?.meta?.sender,
    conversationId: props.conversationId,
  });
  if (!opened) useAlert(t('ROTTA_HUB.REGISTER.FAILED'));
};
</script>

<template>
  <Button
    type="button"
    variant="faded"
    color="blue"
    :size="size"
    icon="i-lucide-file-signature"
    :label="t('ROTTA_HUB.REGISTER.BUTTON')"
    @click="register"
  />
</template>
