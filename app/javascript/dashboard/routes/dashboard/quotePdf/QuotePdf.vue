<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
import { computed, onBeforeUnmount, ref, watch } from 'vue';
import { useAccount } from 'dashboard/composables/useAccount';
import Button from 'dashboard/components-next/button/Button.vue';
import RottaQuotePdfAPI from 'dashboard/api/rottaQuotePdf';
import { parseQuoteText, quoteIssues } from './quoteParser.js';
import { formatMoney } from './quotePdfDocument.js';
import { downloadBlob, renderQuotePdf } from './quotePdfKit.js';

const MISSING_LABELS = {
  client: 'nome do cliente',
  route: 'origem e destino',
  value: 'valor',
};

const { accountId } = useAccount();

const text = ref('');
const previousText = ref('');
const aiNotice = ref('');
const errorMessage = ref('');
const isOrganizing = ref(false);
const isDownloading = ref(false);
const isRendering = ref(false);
const preview = ref(null);
let previewToken = 0;
let previewTimer = null;

const hasText = computed(() => text.value.trim().length > 0);
const parsed = computed(() =>
  hasText.value ? parseQuoteText(text.value) : null
);
const issues = computed(() => (parsed.value ? quoteIssues(parsed.value) : []));
const missing = computed(() =>
  issues.value.filter(issue => issue.blocking).map(issue => issue.field)
);
const isReady = computed(() => hasText.value && !missing.value.length);
const isBusy = computed(() => isOrganizing.value || isDownloading.value);

const joinMissing = fields => {
  const labels = fields.map(field => MISSING_LABELS[field]);
  if (labels.length < 2) return labels[0] || '';
  return `${labels.slice(0, -1).join(', ')} e ${labels.at(-1)}`;
};

const summary = computed(() => {
  const data = parsed.value;
  if (!data) return [];
  const stops = data.route.filter(point => point.kind === 'stop').length;
  const included = data.services.filter(service => service.included);
  const volumes = data.items.reduce((sum, item) => sum + item.qty, 0);
  const priced = data.options.filter(option => option.value !== null);
  return [
    {
      key: 'client',
      label: 'Cliente',
      value: data.client,
      empty: 'Não encontrei o nome do cliente',
      blocking: true,
    },
    {
      key: 'route',
      label: 'Rota',
      value: missing.value.includes('route')
        ? ''
        : `${data.route.map(point => point.value).join(' → ')}${
            stops ? ` (${stops} ${stops > 1 ? 'paradas' : 'parada'})` : ''
          }`,
      empty: 'Faltam origem e destino',
      blocking: true,
    },
    {
      key: 'collection',
      label: 'Coleta',
      value: data.collection,
      empty: 'Não informada',
    },
    {
      key: 'value',
      label: priced.length > 1 ? 'Valores' : 'Valor',
      value: priced
        .map(option =>
          priced.length > 1
            ? `Opção ${option.number || data.options.indexOf(option) + 1}: ${formatMoney(option.value)}`
            : formatMoney(option.value)
        )
        .join('\n'),
      empty: 'Não encontrei nenhum valor em R$',
      blocking: true,
    },
    {
      key: 'services',
      label: 'Serviços',
      value: included.map(service => service.name).join(', '),
      empty: 'Somente transporte',
    },
    {
      key: 'items',
      label: 'Inventário',
      value: data.items.length
        ? `${data.items.length} ${data.items.length > 1 ? 'itens' : 'item'}, ${volumes} ${volumes > 1 ? 'volumes' : 'volume'}`
        : '',
      empty: 'Sem itens: o talão sai com linhas em branco',
    },
  ];
});

const revokePreview = () => {
  if (preview.value?.url) URL.revokeObjectURL(preview.value.url);
};

const refreshPreview = async () => {
  previewToken += 1;
  const token = previewToken;
  if (!isReady.value) {
    revokePreview();
    preview.value = null;
    isRendering.value = false;
    return;
  }
  isRendering.value = true;
  try {
    const result = await renderQuotePdf(parsed.value);
    if (token !== previewToken) return;
    revokePreview();
    preview.value = { ...result, url: URL.createObjectURL(result.blob) };
  } catch (error) {
    if (token !== previewToken) return;
    errorMessage.value = 'Não consegui montar a prévia do PDF. Tente de novo.';
  } finally {
    if (token === previewToken) isRendering.value = false;
  }
};

watch(text, () => {
  errorMessage.value = '';
  clearTimeout(previewTimer);
  previewTimer = setTimeout(refreshPreview, 450);
});

onBeforeUnmount(() => {
  clearTimeout(previewTimer);
  revokePreview();
});

const organize = async () => {
  if (!hasText.value || isOrganizing.value) return false;
  isOrganizing.value = true;
  errorMessage.value = '';
  aiNotice.value = '';
  try {
    const { data } = await RottaQuotePdfAPI.normalize(
      accountId.value,
      text.value
    );
    if (!data?.text) throw new Error('empty');
    previousText.value = text.value;
    text.value = data.text;
    aiNotice.value = 'Texto organizado com IA. Confira os dados antes de baixar.';
    return true;
  } catch (error) {
    errorMessage.value =
      error?.response?.data?.error ||
      'Não foi possível organizar o texto com IA agora.';
    return false;
  } finally {
    isOrganizing.value = false;
  }
};

const undoOrganize = () => {
  text.value = previousText.value;
  previousText.value = '';
  aiNotice.value = '';
};

const clearAll = () => {
  text.value = '';
  previousText.value = '';
  aiNotice.value = '';
  errorMessage.value = '';
};

const download = async () => {
  if (!hasText.value || isBusy.value) return;
  errorMessage.value = '';
  // Faltou algo essencial: a IA tenta organizar o texto antes do PDF.
  if (!isReady.value) {
    const organized = await organize();
    if (!organized) return;
    if (!isReady.value) {
      errorMessage.value = `Ainda falta ${joinMissing(missing.value)} no texto. Complete e tente de novo.`;
      return;
    }
  }
  isDownloading.value = true;
  try {
    const result = await renderQuotePdf(parsed.value);
    downloadBlob(result.blob, result.fileName);
  } catch (error) {
    errorMessage.value = 'Não consegui gerar o PDF. Tente de novo.';
  } finally {
    isDownloading.value = false;
  }
};

const previewSrc = computed(() =>
  preview.value ? `${preview.value.url}#navpanes=0&view=FitH` : ''
);
</script>

<template>
  <section class="flex flex-col w-full min-h-[calc(100vh-7rem)] gap-5 pb-8">
    <header class="flex flex-wrap items-end justify-between gap-4 px-1">
      <div class="max-w-2xl">
        <h1 class="text-2xl font-semibold tracking-tight text-n-slate-12">
          PDF do orçamento
        </h1>
        <p class="mt-1 text-sm leading-6 text-n-slate-11">
          Cole o orçamento enviado ao cliente. O PDF sai no talão da Rotta,
          com CNPJ e contatos da empresa, e ganha páginas extras quando o
          inventário é grande.
        </p>
      </div>
      <div class="flex flex-wrap items-center gap-2">
        <Button
          variant="ghost"
          color="slate"
          size="sm"
          icon="i-lucide-eraser"
          :disabled="!hasText || isBusy"
          @click="clearAll"
        >
          Limpar
        </Button>
        <Button
          variant="faded"
          color="blue"
          size="sm"
          icon="i-lucide-sparkles"
          :is-loading="isOrganizing && !isDownloading"
          :disabled="!hasText || isBusy"
          @click="organize"
        >
          Arrumar com IA
        </Button>
        <Button
          color="blue"
          size="sm"
          icon="i-lucide-download"
          :is-loading="isDownloading || (isOrganizing && !isReady)"
          :disabled="!hasText || isBusy"
          data-testid="quote-pdf-download"
          @click="download"
        >
          Baixar PDF
        </Button>
      </div>
    </header>

    <div
      v-if="errorMessage"
      role="alert"
      class="flex items-start gap-2 px-4 py-3 text-sm rounded-xl bg-n-ruby-2 text-n-ruby-11"
    >
      <span class="i-lucide-circle-alert size-4 mt-0.5 shrink-0" />
      <span>{{ errorMessage }}</span>
    </div>
    <div
      v-else-if="aiNotice"
      role="status"
      class="flex flex-wrap items-center justify-between gap-3 px-4 py-3 text-sm rounded-xl bg-n-blue-2 text-n-blue-11"
    >
      <span class="flex items-center gap-2">
        <span class="i-lucide-sparkles size-4 shrink-0" />
        {{ aiNotice }}
      </span>
      <button
        v-if="previousText"
        type="button"
        class="font-medium underline underline-offset-2 hover:no-underline focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand rounded"
        @click="undoOrganize"
      >
        Voltar ao texto original
      </button>
    </div>

    <div
      class="grid flex-1 min-h-0 grid-cols-1 gap-5 lg:grid-cols-[minmax(0,0.9fr)_minmax(0,1.1fr)]"
    >
      <div class="flex flex-col min-w-0 gap-5">
        <section
          class="flex flex-col overflow-hidden border rounded-2xl border-n-weak bg-n-surface-1"
        >
          <label
            for="quote-pdf-text"
            class="px-5 pt-4 pb-1 text-sm font-medium text-n-slate-12"
          >
            Texto do orçamento
          </label>
          <p class="px-5 pb-3 text-xs leading-5 text-n-slate-10">
            Serve o orçamento da calculadora, uma versão editada à mão ou
            anotações soltas. Se faltar algo, a IA organiza antes de gerar.
          </p>
          <textarea
            id="quote-pdf-text"
            v-model="text"
            spellcheck="false"
            placeholder="ORÇAMENTO FINAL - ROTTA BRASIL EXPRESS&#10;👤 CLIENTE: …&#10;📍 ORIGEM: …&#10;📍 DESTINO: …"
            class="w-full min-h-[22rem] lg:min-h-[26rem] px-5 py-4 m-0 text-sm leading-6 border-0 border-t rounded-none resize-y border-n-weak bg-n-surface-1 text-n-slate-12 placeholder:text-n-slate-9 focus:outline-none focus-visible:ring-2 focus-visible:ring-inset focus-visible:ring-n-brand"
          />
        </section>

        <section
          v-if="parsed"
          aria-live="polite"
          class="border rounded-2xl border-n-weak bg-n-surface-1"
        >
          <h2 class="px-5 pt-4 pb-2 text-sm font-medium text-n-slate-12">
            O que vai no PDF
          </h2>
          <dl class="px-5 pb-4">
            <div
              v-for="row in summary"
              :key="row.key"
              class="grid grid-cols-[6.5rem_minmax(0,1fr)] gap-3 py-2 text-sm border-t border-n-weak first:border-t-0"
            >
              <dt class="flex items-center gap-1.5 text-n-slate-11">
                <span
                  :class="
                    row.value
                      ? 'i-lucide-check text-n-teal-10'
                      : row.blocking
                        ? 'i-lucide-circle-alert text-n-ruby-10'
                        : 'i-lucide-minus text-n-slate-9'
                  "
                  class="size-3.5 shrink-0"
                  aria-hidden="true"
                />
                {{ row.label }}
              </dt>
              <dd
                class="m-0 whitespace-pre-line break-words"
                :class="
                  row.value
                    ? 'text-n-slate-12'
                    : row.blocking
                      ? 'text-n-ruby-11'
                      : 'text-n-slate-10'
                "
              >
                {{ row.value || row.empty }}
              </dd>
            </div>
          </dl>
        </section>
      </div>

      <section
        class="flex-col hidden min-w-0 overflow-hidden border lg:flex rounded-2xl border-n-weak bg-n-surface-1"
        aria-label="Prévia do PDF"
      >
        <div
          class="flex items-center justify-between gap-3 px-5 py-3 border-b border-n-weak"
        >
          <h2 class="text-sm font-medium text-n-slate-12">Prévia</h2>
          <span
            v-if="preview"
            class="text-xs tabular-nums text-n-slate-10"
          >
            {{ preview.number }}, {{ preview.pages }}
            {{ preview.pages > 1 ? 'páginas' : 'página' }}
          </span>
          <span
            v-else-if="isRendering"
            class="flex items-center gap-1.5 text-xs text-n-slate-10"
          >
            <span class="i-lucide-loader-circle size-3.5 animate-spin" />
            Montando
          </span>
        </div>
        <iframe
          v-if="preview"
          :key="preview.url"
          :src="previewSrc"
          title="Prévia do PDF do orçamento"
          class="flex-1 w-full min-h-[42rem] border-0 bg-n-alpha-1"
        />
        <div
          v-else
          class="flex flex-col items-center justify-center flex-1 min-h-[42rem] px-8 text-center"
        >
          <span
            class="i-lucide-file-text size-10 text-n-slate-8"
            aria-hidden="true"
          />
          <p class="max-w-xs mt-3 text-sm leading-6 text-n-slate-11">
            <template v-if="!hasText">
              Cole o orçamento para ver o PDF aqui.
            </template>
            <template v-else-if="missing.length">
              Falta {{ joinMissing(missing) }}. Complete o texto ou use
              "Arrumar com IA".
            </template>
            <template v-else>Montando a prévia…</template>
          </p>
        </div>
      </section>
    </div>
  </section>
</template>
