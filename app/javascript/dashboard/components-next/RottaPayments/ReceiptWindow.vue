<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onBeforeUnmount, ref, shallowRef, watch } from 'vue';
import RottaWindow from 'dashboard/components-next/RottaWindow/RottaWindow.vue';
import PdfPages from 'dashboard/components-next/message/chips/PdfPages.vue';
import { sameOriginStorageUrl } from 'dashboard/helper/URLHelper';
import { dayAndTime, formatBRL } from 'dashboard/helper/rottaPayments';

// One receipt, photo or PDF, in a window of its own over the Financeiro.
const props = defineProps({
  receipt: { type: Object, required: true },
  stage: { type: String, default: '' },
});
const emit = defineEmits(['close', 'message']);

const frame = ref(null);
const state = ref('loading');
const file = shallowRef(null);
const url = ref('');
let turn = 0;

const isPdf = computed(() => props.receipt.kind === 'pdf');
const subtitle = computed(() =>
  [props.stage, props.receipt.paid_on ? dayAndTime(props.receipt.paid_on) : '']
    .filter(Boolean)
    .join(', ')
);

const release = () => {
  if (url.value) URL.revokeObjectURL(url.value);
  url.value = '';
  file.value = null;
};
const load = async () => {
  turn += 1;
  const mine = turn;
  release();
  state.value = 'loading';
  try {
    const answer = await fetch(sameOriginStorageUrl(props.receipt.url));
    if (!answer.ok) throw new Error('arquivo');
    const blob = await answer.blob();
    if (mine !== turn) return;
    file.value = blob;
    url.value = URL.createObjectURL(blob);
    state.value = 'ready';
  } catch {
    if (mine === turn) state.value = 'error';
  }
};
watch(
  () => props.receipt.id,
  () => {
    load();
    frame.value?.focus();
  },
  { immediate: true }
);
onBeforeUnmount(() => {
  turn += 1;
  release();
});
</script>

<template>
  <RottaWindow
    ref="frame"
    label="Comprovante de pagamento"
    pill="Comprovante"
    :width="700"
    :height="760"
    :min-width="580"
    :min-height="380"
    :pill-slot="1"
    storage-key="rotta_receipt_window"
    flush
    @close="emit('close')"
  >
    <template #center>
      <div class="rc__title">
        <strong>{{
          receipt.amount ? formatBRL(receipt.amount) : 'Comprovante'
        }}</strong>
        <span>{{ subtitle }}</span>
      </div>
    </template>
    <template #actions>
      <button
        type="button"
        class="fin-btn"
        @click="emit('message', receipt.message_id)"
      >
        <span class="i-lucide-message-circle size-4" aria-hidden="true" />
        Ver na conversa
      </button>
      <a
        class="fin-btn"
        :class="{ 'is-off': state !== 'ready' }"
        :href="url || undefined"
        :download="receipt.name || 'comprovante'"
      >
        <span class="i-lucide-arrow-down-to-line size-4" aria-hidden="true" />
        Baixar
      </a>
    </template>

    <div class="rc">
      <p v-if="state === 'loading'" class="rc__state" role="status">
        Abrindo o comprovante…
      </p>
      <div v-else-if="state === 'error'" class="rc__state" role="alert">
        <p>Não consegui abrir este comprovante.</p>
        <button type="button" class="fin-btn is-main" @click="load">
          Tentar de novo
        </button>
      </div>
      <PdfPages v-else-if="isPdf" :key="url" :blob="file" />
      <img v-else :src="url" alt="Comprovante enviado pelo cliente" />
    </div>
  </RottaWindow>
</template>

<style scoped>
.rc__title {
  display: grid;
  min-width: 0;
  line-height: 1.2;
  text-align: center;
}

.rc__title strong {
  font-size: 0.8125rem;
  font-weight: 650;
}

.rc__title span {
  overflow: hidden;
  font-size: 0.6875rem;
  color: var(--f-ink-2);
  text-overflow: ellipsis;
  white-space: nowrap;
}

.rc {
  height: 100%;
  padding: 0.75rem;
  overflow: auto;
  overscroll-behavior: contain;
  background: var(--f-field);
}

.rc img {
  display: block;
  width: 100%;
  max-width: 40rem;
  height: auto;
  margin: 0 auto;
  border-radius: 0.5rem;
}

.rc__state {
  display: grid;
  gap: 0.75rem;
  place-content: center;
  justify-items: center;
  height: 100%;
  margin: 0;
  font-size: 0.875rem;
  color: var(--f-ink-2);
}

.fin-btn.is-off {
  pointer-events: none;
  opacity: 0.5;
}
</style>
