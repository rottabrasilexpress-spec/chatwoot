<script setup>
import { computed, onBeforeUnmount, onMounted, ref } from 'vue';
import { useI18n } from 'vue-i18n';

import { useMessageContext } from '../provider.js';
import BaseBubble from './Base.vue';
import PdfPreview from '../chips/PdfPreview.vue';
import { loadPdfPages, pdfPagesFor } from '../chips/pdfPages.js';
import {
  documentMetaLine,
  fileKind,
  middleEllipsis,
} from '../helpers/rottaMessageUi';
import { sameOriginStorageUrl } from 'dashboard/helper/URLHelper';

const { attachments } = useMessageContext();
const { t } = useI18n();

const attachment = computed(() => attachments.value[0] || {});
const url = computed(() => attachment.value.dataUrl || '');

const fileName = computed(() => {
  const raw = url.value.substring(url.value.lastIndexOf('/') + 1).split('?')[0];
  if (!raw) return t('CONVERSATION.UNKNOWN_FILE_TYPE');
  try {
    return decodeURIComponent(raw);
  } catch {
    return raw;
  }
});

const extension = computed(() => {
  const fromAttachment = String(attachment.value.extension || '')
    .replace('.', '')
    .toLowerCase();
  if (fromAttachment) return fromAttachment;
  const parts = fileName.value.split('.');
  return parts.length > 1 ? parts.pop().toLowerCase() : '';
});

const kind = computed(() => fileKind(extension.value));
const isPdf = computed(() => kind.value.kind === 'pdf');
const shortName = computed(() => middleEllipsis(fileName.value, 30));

// Same-origin links let `download` save the file instead of opening a tab.
const fileUrl = computed(() => sameOriginStorageUrl(url.value));

const pages = computed(() => (isPdf.value ? pdfPagesFor(fileUrl.value) : 0));
const details = computed(() =>
  documentMetaLine({
    extension: extension.value,
    pages: pages.value,
    size: attachment.value.fileSize,
  })
);

const isPreviewOpen = ref(false);
const openPreview = () => {
  if (url.value) isPreviewOpen.value = true;
};

// Count the PDF's pages once the card scrolls into view.
const cardEl = ref(null);
let observer = null;
onMounted(() => {
  if (!isPdf.value) return;
  const count = () => loadPdfPages(fileUrl.value, attachment.value.fileSize);
  if (typeof IntersectionObserver === 'undefined' || !cardEl.value) {
    count();
    return;
  }
  observer = new IntersectionObserver(entries => {
    if (!entries.some(entry => entry.isIntersecting)) return;
    observer?.disconnect();
    observer = null;
    count();
  });
  observer.observe(cardEl.value);
});
onBeforeUnmount(() => observer?.disconnect());
</script>

<template>
  <BaseBubble class="p-1" data-bubble-name="document">
    <div
      ref="cardEl"
      class="rotta-doc"
      :class="`rotta-doc--${kind.kind}`"
      :title="fileName"
    >
      <button
        v-if="isPdf"
        type="button"
        class="rotta-doc__open"
        :aria-label="t('ROTTA_MESSAGE.DOCUMENT.OPEN', { name: fileName })"
        @click.stop="openPreview"
      >
        <span class="rotta-doc__icon" aria-hidden="true">
          <span :class="kind.icon" class="size-5" />
        </span>
        <span class="rotta-doc__body">
          <span class="rotta-doc__name">{{ shortName }}</span>
          <span v-if="details" class="rotta-doc__info">{{ details }}</span>
        </span>
      </button>
      <a
        v-else
        :href="fileUrl"
        target="_blank"
        rel="noreferrer noopener nofollow"
        class="rotta-doc__open"
        :aria-label="t('ROTTA_MESSAGE.DOCUMENT.OPEN', { name: fileName })"
      >
        <span class="rotta-doc__icon" aria-hidden="true">
          <span :class="kind.icon" class="size-5" />
        </span>
        <span class="rotta-doc__body">
          <span class="rotta-doc__name">{{ shortName }}</span>
          <span v-if="details" class="rotta-doc__info">{{ details }}</span>
        </span>
      </a>
      <a
        :href="fileUrl"
        :download="fileName"
        target="_blank"
        rel="noreferrer noopener nofollow"
        class="rotta-doc__download"
        :title="t('ROTTA_MESSAGE.DOCUMENT.DOWNLOAD', { name: fileName })"
        :aria-label="t('ROTTA_MESSAGE.DOCUMENT.DOWNLOAD', { name: fileName })"
        @click.stop
      >
        <span class="i-lucide-arrow-down-to-line size-4" aria-hidden="true" />
      </a>
    </div>
    <PdfPreview
      v-if="isPdf"
      v-model:open="isPreviewOpen"
      :url="fileUrl"
      :file-name="fileName"
      :meta="details"
    />
  </BaseBubble>
</template>

<style scoped>
/* WhatsApp document card: tinted row filling the bubble with a 4px frame. */
.rotta-doc {
  --doc-tint: var(--slate-9);
  --doc-ink: var(--slate-11);

  display: flex;
  align-items: center;
  gap: 0.25rem;
  box-sizing: border-box;
  width: 18.5rem;
  max-width: 100%;
  padding: 0.5rem 0.5rem 0.5rem 0.5rem;
  color: rgb(var(--slate-12));
  background: rgb(var(--slate-12) / 0.045);
  border-radius: 9px;
  transition: background-color 150ms var(--mac-ease, ease);
}

.rotta-doc:hover {
  background: rgb(var(--slate-12) / 0.075);
}

.rotta-doc--pdf {
  --doc-tint: var(--ruby-9);
  --doc-ink: var(--ruby-11);
}

.rotta-doc--doc {
  --doc-tint: var(--blue-9);
  --doc-ink: var(--blue-11);
}

.rotta-doc--sheet {
  --doc-tint: var(--teal-9);
  --doc-ink: var(--teal-11);
}

.rotta-doc--slides {
  --doc-tint: var(--amber-9);
  --doc-ink: var(--amber-11);
}

.rotta-doc__open {
  display: flex;
  flex: 1 1 auto;
  min-width: 0;
  align-items: center;
  gap: 0.625rem;
  padding: 0;
  color: inherit;
  text-align: start;
  text-decoration: none;
  background: none;
  border: 0;
  border-radius: 6px;
  cursor: pointer;
}

button.rotta-doc__open {
  cursor: zoom-in;
}

.rotta-doc__icon {
  display: grid;
  flex: 0 0 auto;
  width: 2.375rem;
  height: 2.75rem;
  place-items: center;
  color: rgb(var(--doc-ink));
  background: rgb(var(--doc-tint) / 0.14);
  border-radius: 6px;
}

.rotta-doc__body {
  display: flex;
  flex: 1 1 auto;
  min-width: 0;
  flex-direction: column;
  gap: 0.125rem;
}

.rotta-doc__name {
  overflow: hidden;
  font-size: 0.875rem;
  line-height: 1.3;
  white-space: nowrap;
  text-overflow: ellipsis;
}

.rotta-doc__info {
  color: rgb(var(--slate-10));
  font-size: 11px;
  font-variant-numeric: tabular-nums;
}

.rotta-doc__download {
  display: grid;
  flex: 0 0 auto;
  width: 2.25rem;
  height: 2.25rem;
  place-items: center;
  color: rgb(var(--slate-11));
  text-decoration: none;
  border-radius: 999px;
  box-shadow: inset 0 0 0 1px var(--mac-hairline);
  transition:
    background-color 150ms var(--mac-ease, ease),
    color 150ms var(--mac-ease, ease);
}

.rotta-doc__download:hover {
  color: rgb(var(--slate-12));
  background: var(--mac-hover);
}

.rotta-doc__download:active {
  background: var(--mac-press);
}

.rotta-doc__open:focus-visible,
.rotta-doc__download:focus-visible {
  outline: 2px solid var(--mac-focus);
  outline-offset: 2px;
}

@media (prefers-reduced-motion: reduce) {
  .rotta-doc,
  .rotta-doc__download {
    transition: none;
  }
}
</style>
