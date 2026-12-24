<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onBeforeUnmount, ref, shallowRef, watch } from 'vue';
import RottaWindow from 'dashboard/components-next/RottaWindow/RottaWindow.vue';
import PdfPages from 'dashboard/components-next/message/chips/PdfPages.vue';
import { drawsPdfInPage } from 'dashboard/helper/pdfViewer';
import { quotePdfName } from 'dashboard/helper/rottaQuotePdf';
import { formatBRL, quoteDay } from 'dashboard/helper/rottaQuoteHistory';

// The PDF of one quote, made in the browser: to look at, to download or to put
// in the message field. Nothing is sent from here.
const props = defineProps({
  // { data, at, missing, withoutItems, expiredAt } of quotePdfOf()
  sheet: { type: Object, required: true },
  title: { type: String, default: '' },
});
const emit = defineEmits(['close', 'attach']);

const MISSING = {
  client: 'o nome do cliente',
  route: 'a origem e o destino',
  value: 'o valor',
};

const pdfWindow = ref(null);
const state = ref('making');
const file = shallowRef(null);
const url = ref('');
const inPage = drawsPdfInPage();
let turn = 0;

const missing = computed(() =>
  props.sheet.missing.map(field => MISSING[field]).join(' e ')
);
const amounts = computed(() =>
  props.sheet.data.options
    .filter(option => option.value)
    .map(option => formatBRL(option.value))
    .join(' ou ')
);
const subtitle = computed(() =>
  [props.title, quoteDay(props.sheet.at)].filter(Boolean).join(', ')
);
const expired = computed(
  () => props.sheet.expiredAt && quoteDay(props.sheet.expiredAt).slice(0, 5)
);

const release = () => {
  if (url.value) URL.revokeObjectURL(url.value);
  url.value = '';
  file.value = null;
};

const make = async () => {
  turn += 1;
  const mine = turn;
  release();
  if (props.sheet.missing.length) {
    state.value = 'missing';
    return;
  }
  state.value = 'making';
  try {
    const { renderQuotePdf } = await import(
      'dashboard/routes/dashboard/quotePdf/quotePdfKit.js'
    );
    // Dated on the day it was sent: the deadline is the one the client has.
    const made = await renderQuotePdf(props.sheet.data, {
      now: props.sheet.at,
    });
    if (mine !== turn) return;
    file.value = new File(
      [made.blob],
      quotePdfName(made.fileName, props.sheet.at),
      // The moment it was sent tells this quote from another of the same day.
      { type: 'application/pdf', lastModified: props.sheet.at.getTime() }
    );
    url.value = URL.createObjectURL(file.value);
    state.value = 'ready';
  } catch {
    if (mine === turn) state.value = 'error';
  }
};
watch(
  () => props.sheet,
  () => {
    make();
    pdfWindow.value?.focus();
  },
  { immediate: true }
);

const download = async () => {
  const { downloadBlob } = await import(
    'dashboard/routes/dashboard/quotePdf/quotePdfKit.js'
  );
  if (file.value) downloadBlob(file.value, file.value.name);
};

onBeforeUnmount(() => {
  turn += 1;
  release();
});
</script>

<template>
  <RottaWindow
    ref="pdfWindow"
    label="PDF do orçamento"
    pill="PDF do orçamento"
    :width="760"
    :height="860"
    :min-width="420"
    :min-height="420"
    :pill-slot="1"
    storage-key="rotta_quote_pdf_window"
    flush
    @close="emit('close')"
  >
    <template #center>
      <div class="qp__title">
        <strong>{{ amounts || 'PDF do orçamento' }}</strong>
        <span>{{ subtitle }}</span>
      </div>
    </template>
    <template #actions>
      <button
        type="button"
        class="fin-btn"
        :disabled="state !== 'ready'"
        @click="download"
      >
        <span class="i-lucide-arrow-down-to-line size-4" aria-hidden="true" />
        Baixar
      </button>
      <button
        type="button"
        class="fin-btn is-main"
        :disabled="state !== 'ready'"
        @click="emit('attach', file)"
      >
        <span class="i-lucide-paperclip size-4" aria-hidden="true" />
        Pôr na conversa
      </button>
    </template>

    <div class="qp">
      <p v-if="state === 'ready' && expired" class="qp__note" role="status">
        <span class="i-lucide-clock-alert size-4" aria-hidden="true" />
        Este orçamento venceu em {{ expired }}. O PDF sai com a data em que ele
        foi enviado.
      </p>
      <p
        v-else-if="state === 'ready' && sheet.withoutItems"
        class="qp__note"
        role="status"
      >
        <span class="i-lucide-info size-4" aria-hidden="true" />
        Este orçamento não tem lista de itens. O PDF sai com as linhas em
        branco.
      </p>
      <iframe
        v-if="state === 'ready' && inPage"
        :src="`${url}#navpanes=0&view=FitH`"
        title="PDF do orçamento"
        class="qp__frame"
      />
      <div v-else-if="state === 'ready'" class="qp__pages">
        <PdfPages :key="url" :blob="file" />
      </div>
      <div v-else-if="state === 'making'" class="qp__state" role="status">
        <span
          class="i-lucide-loader-circle size-6 animate-spin"
          aria-hidden="true"
        />
        Montando o PDF
      </div>
      <div v-else class="qp__state" role="alert">
        <span class="i-lucide-file-x size-7" aria-hidden="true" />
        <template v-if="state === 'missing'">
          Falta {{ missing }} neste orçamento. Preencha no perfil e abra o PDF
          de novo.
        </template>
        <template v-else>
          Não consegui montar o PDF agora.
          <button type="button" class="fin-btn" @click="make">
            Tentar de novo
          </button>
        </template>
      </div>
    </div>
  </RottaWindow>
</template>

<style src="../RottaPayments/tokens.css"></style>

<style scoped>
.qp {
  display: flex;
  flex-direction: column;
  height: 100%;
}

.qp__title {
  display: flex;
  flex-direction: column;
  min-width: 0;
  line-height: 1.25;
  text-align: center;
}

.qp__title strong {
  overflow: hidden;
  color: var(--f-ink);
  font-size: 0.875rem;
  font-weight: 650;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.qp__title span {
  overflow: hidden;
  color: var(--f-ink-2);
  font-size: 0.75rem;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.qp__note {
  display: flex;
  flex-shrink: 0;
  gap: 0.5rem;
  align-items: center;
  margin: 0;
  padding: 0.6rem 1rem;
  color: var(--f-amber);
  font-size: 0.8125rem;
  line-height: 1.4;
  background: var(--f-amber-soft);
}

.qp__note > span {
  flex-shrink: 0;
}

.qp__frame {
  flex: 1;
  width: 100%;
  min-height: 0;
  border: 0;
}

.qp__pages {
  flex: 1;
  min-height: 0;
  overflow: auto;
}

.qp__state {
  display: flex;
  flex: 1;
  flex-direction: column;
  gap: 0.75rem;
  align-items: center;
  justify-content: center;
  padding: 2rem;
  color: var(--f-ink-2);
  font-size: 0.875rem;
  line-height: 1.5;
  text-align: center;
}
</style>
