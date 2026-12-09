<script setup>
import { ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import Button from 'dashboard/components-next/button/Button.vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { reserveHubWindow } from 'dashboard/helper/rottaHubTrail';

// Opens a new hub registration pre-filled by the server with the phone, the
// addresses the client fully confirmed and the collection date. The name and
// documents are left for the hub's document reader.
const props = defineProps({
  conversationId: { type: [Number, String], required: true },
  size: { type: String, default: 'sm' },
});

const { t } = useI18n();
const dialogRef = ref(null);
const creating = ref(false);

const register = async () => {
  if (creating.value) return;
  creating.value = true;
  const hubWindow = reserveHubWindow();
  try {
    const { data } = await RottaHubAPI.createDraft(props.conversationId);
    hubWindow.go(data.url);
    dialogRef.value?.close();
  } catch (error) {
    hubWindow.release();
    useAlert(error?.response?.data?.error || t('ROTTA_HUB.REGISTER.FAILED'));
  } finally {
    creating.value = false;
  }
};
</script>

<template>
  <Button
    type="button"
    variant="faded"
    color="blue"
    :size="size"
    icon="i-lucide-user-plus"
    :label="t('ROTTA_HUB.REGISTER.BUTTON')"
    @click="dialogRef?.open()"
  />
  <Dialog
    ref="dialogRef"
    :title="t('ROTTA_HUB.REGISTER.TITLE')"
    :description="t('ROTTA_HUB.REGISTER.DESCRIPTION')"
    :cancel-button-label="t('ROTTA_HUB.DIALOG.STAY')"
    :confirm-button-label="t('ROTTA_HUB.REGISTER.CONFIRM')"
    :is-loading="creating"
    width="md"
    @confirm="register"
  />
</template>
