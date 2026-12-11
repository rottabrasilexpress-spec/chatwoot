<script setup>
import { computed, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import Dialog from 'dashboard/components-next/dialog/Dialog.vue';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { reserveHubWindow } from 'dashboard/helper/rottaHubTrail';
import { contractDocuments } from './makeContract';

// "Fazer contrato" on a client's document: the server reads the conversation,
// opens a contract draft in the hub and sends the document to the hub's
// reader. The hub tab is reserved on the click so the browser allows it.
const props = defineProps({
  conversationId: { type: [Number, String], required: true },
  messageId: { type: [Number, String], required: true },
  attachments: { type: Array, default: () => [] },
});
const emit = defineEmits(['close']);

const { t } = useI18n();
const dialogRef = ref(null);
const creating = ref(false);
const documents = computed(() => contractDocuments(props.attachments));
const fills = computed(() => [
  t('ROTTA_HUB.CONTRACT.FILL_DOCUMENT'),
  t('ROTTA_HUB.CONTRACT.FILL_ADDRESSES'),
  t('ROTTA_HUB.CONTRACT.FILL_DATES'),
  t('ROTTA_HUB.CONTRACT.FILL_ITEMS'),
  t('ROTTA_HUB.CONTRACT.FILL_HELPERS'),
  t('ROTTA_HUB.CONTRACT.FILL_VALUE'),
]);

const fileSize = bytes => {
  const size = Number(bytes) || 0;
  if (size >= 1024 * 1024)
    return `${(size / 1024 / 1024).toFixed(1).replace('.', ',')} MB`;
  return `${Math.max(1, Math.round(size / 1024))} KB`;
};

onMounted(() => dialogRef.value?.open());

const close = () => {
  if (creating.value) return;
  dialogRef.value?.close();
};

const confirm = async () => {
  if (creating.value) return;
  creating.value = true;
  const hubWindow = reserveHubWindow();
  hubWindow.progress?.({
    title: t('ROTTA_HUB.CONTRACT.PROGRESS_TITLE'),
    message: t('ROTTA_HUB.CONTRACT.PROGRESS_MESSAGE'),
    steps: [
      t('ROTTA_HUB.CONTRACT.STEP_CHAT'),
      t('ROTTA_HUB.CONTRACT.STEP_OPEN'),
      t('ROTTA_HUB.CONTRACT.STEP_READ'),
      t('ROTTA_HUB.CONTRACT.STEP_DATES'),
    ],
    step: 0,
  });
  try {
    const { data } = await RottaHubAPI.createContractDraft(
      props.conversationId,
      props.messageId
    );
    hubWindow.go(data.url);
    creating.value = false;
    dialogRef.value?.close();
  } catch (error) {
    hubWindow.release();
    creating.value = false;
    useAlert(error?.response?.data?.error || t('ROTTA_HUB.CONTRACT.FAILED'));
  }
};
</script>

<template>
  <Dialog
    ref="dialogRef"
    :title="t('ROTTA_HUB.CONTRACT.TITLE')"
    :description="t('ROTTA_HUB.CONTRACT.DESCRIPTION')"
    width="md"
    @close="emit('close')"
    @confirm="confirm"
  >
    <div class="flex flex-col gap-4">
      <ul class="m-0 flex list-none flex-col gap-2 p-0">
        <li
          v-for="document in documents"
          :key="document.id"
          class="make-contract__file flex items-center gap-3 rounded-lg px-3 py-2"
        >
          <span
            :class="document.isPdf ? 'i-lucide-file-text' : 'i-lucide-image'"
            class="make-contract__file-icon size-4 flex-shrink-0"
            aria-hidden="true"
          />
          <span class="min-w-0 flex-1 truncate text-sm text-n-slate-12">
            {{ document.name }}
          </span>
          <span class="flex-shrink-0 text-xs text-n-slate-11">
            {{ fileSize(document.size) }}
          </span>
        </li>
      </ul>
      <div>
        <p class="mb-2 text-sm font-medium text-n-slate-12">
          {{ t('ROTTA_HUB.CONTRACT.FILLS_LABEL') }}
        </p>
        <ul class="m-0 grid list-none grid-cols-2 gap-x-4 gap-y-1.5 p-0">
          <li
            v-for="fill in fills"
            :key="fill"
            class="flex items-center gap-2 text-sm text-n-slate-11"
          >
            <span
              class="i-lucide-check make-contract__check size-3.5 flex-shrink-0"
              aria-hidden="true"
            />
            {{ fill }}
          </li>
        </ul>
      </div>
      <p class="mb-0 text-xs text-n-slate-11">
        {{
          creating
            ? t('ROTTA_HUB.CONTRACT.WORKING')
            : t('ROTTA_HUB.CONTRACT.SAFE')
        }}
      </p>
    </div>
    <template #footer>
      <div class="flex w-full items-center justify-between gap-3">
        <button
          type="button"
          class="make-contract__cancel w-full rounded-lg px-3 py-2 text-sm font-medium"
          :disabled="creating"
          @click="close"
        >
          {{ t('ROTTA_HUB.DIALOG.STAY') }}
        </button>
        <button
          type="submit"
          class="make-contract__confirm flex w-full items-center justify-center gap-2 rounded-lg px-3 py-2 text-sm font-semibold"
          :disabled="creating"
          :aria-busy="creating"
        >
          <span
            :class="
              creating
                ? 'i-lucide-loader-circle animate-spin'
                : 'i-lucide-file-signature'
            "
            class="size-4"
            aria-hidden="true"
          />
          {{
            creating
              ? t('ROTTA_HUB.CONTRACT.PREPARING')
              : t('ROTTA_HUB.CONTRACT.CONFIRM')
          }}
        </button>
      </div>
    </template>
  </Dialog>
</template>

<style scoped>
.make-contract__file {
  background: rgb(234 88 12 / 0.06);
  box-shadow: inset 0 0 0 1px rgb(234 88 12 / 0.22);
}
.make-contract__file-icon,
.make-contract__check {
  color: #ea580c;
}
.make-contract__cancel {
  @apply bg-n-alpha-2 text-n-slate-12 outline-none transition-colors;
}
.make-contract__cancel:hover:not(:disabled) {
  @apply bg-n-alpha-3;
}
.make-contract__confirm {
  background: #ea580c;
  color: #fff;
  box-shadow:
    0 1px 0 rgb(255 255 255 / 0.25) inset,
    0 6px 16px -6px rgb(234 88 12 / 0.65);
  transition:
    background-color 150ms ease,
    box-shadow 150ms ease;
}
.make-contract__confirm:hover:not(:disabled) {
  background: #c2410c;
}
.make-contract__cancel:focus-visible,
.make-contract__confirm:focus-visible {
  outline: 2px solid #ea580c;
  outline-offset: 2px;
}
.make-contract__confirm:disabled,
.make-contract__cancel:disabled {
  cursor: wait;
  opacity: 0.75;
}
</style>
