<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { getFileInfo } from '@chatwoot/utils';
import { sameOriginStorageUrl } from 'dashboard/helper/URLHelper';

import PdfPreview from './PdfPreview.vue';
import { pdfPagesFor } from './pdfPages.js';
import {
  documentMetaLine,
  fileKind,
  middleEllipsis,
} from '../helpers/rottaMessageUi';

// Compact document row used for files sent together with text (and in
// search results, so it must not depend on a message context).
const { attachment } = defineProps({
  attachment: {
    type: Object,
    required: true,
  },
});

const { t } = useI18n();

const rawUrl = computed(
  () => attachment?.dataUrl || attachment?.data_url || ''
);
const fileUrl = computed(() => sameOriginStorageUrl(rawUrl.value));

const fileDetails = computed(() => getFileInfo(rawUrl.value));

const fileName = computed(() => {
  const { name } = fileDetails.value;
  if (!name) return t('CONVERSATION.UNKNOWN_FILE_TYPE');
  try {
    return decodeURIComponent(name);
  } catch {
    return name;
  }
});

const extension = computed(() =>
  String(fileDetails.value.type || attachment?.extension || '').toLowerCase()
);
const kind = computed(() => fileKind(extension.value));
const isPdf = computed(() => kind.value.kind === 'pdf');
const shortName = computed(() => middleEllipsis(fileName.value, 28));
const details = computed(() =>
  documentMetaLine({
    extension: extension.value,
    pages: isPdf.value ? pdfPagesFor(fileUrl.value) : 0,
    size: attachment?.fileSize ?? attachment?.file_size,
  })
);

const isPreviewOpen = ref(false);
</script>

<template>
  <div
    class="rotta-file-chip"
    :class="`rotta-file-chip--${kind.kind}`"
    :title="fileName"
  >
    <component
      :is="isPdf ? 'button' : 'a'"
      :type="isPdf ? 'button' : undefined"
      :href="isPdf ? undefined : fileUrl"
      :target="isPdf ? undefined : '_blank'"
      :rel="isPdf ? undefined : 'noreferrer noopener nofollow'"
      class="rotta-file-chip__open"
      :aria-label="t('ROTTA_MESSAGE.DOCUMENT.OPEN', { name: fileName })"
      @click.stop="isPdf && (isPreviewOpen = true)"
    >
      <span class="rotta-file-chip__icon" aria-hidden="true">
        <span :class="kind.icon" class="size-4" />
      </span>
      <span class="rotta-file-chip__body">
        <span class="rotta-file-chip__name">{{ shortName }}</span>
        <span v-if="details" class="rotta-file-chip__info">{{ details }}</span>
      </span>
    </component>
    <a
      class="rotta-file-chip__download"
      :href="fileUrl"
      :download="fileName"
      rel="noreferrer noopener nofollow"
      target="_blank"
      :title="t('ROTTA_MESSAGE.DOCUMENT.DOWNLOAD', { name: fileName })"
      :aria-label="t('ROTTA_MESSAGE.DOCUMENT.DOWNLOAD', { name: fileName })"
      @click.stop
    >
      <span class="i-lucide-arrow-down-to-line size-4" aria-hidden="true" />
    </a>
    <PdfPreview
      v-if="isPdf"
      v-model:open="isPreviewOpen"
      :url="fileUrl"
      :file-name="fileName"
      :meta="details"
    />
  </div>
</template>

<style scoped>
.rotta-file-chip {
  --doc-tint: var(--slate-9);
  --doc-ink: var(--slate-11);

  display: flex;
  align-items: center;
  gap: 0.25rem;
  width: 17rem;
  max-width: 100%;
  min-height: 2.75rem;
  padding: 0.25rem 0.25rem 0.25rem 0.375rem;
  color: rgb(var(--slate-12));
  background: rgb(var(--slate-12) / 0.045);
  border-radius: 8px;
  transition: background-color 150ms var(--mac-ease, ease);
}

.rotta-file-chip:hover {
  background: rgb(var(--slate-12) / 0.075);
}

.rotta-file-chip--pdf {
  --doc-tint: var(--ruby-9);
  --doc-ink: var(--ruby-11);
}

.rotta-file-chip--doc {
  --doc-tint: var(--blue-9);
  --doc-ink: var(--blue-11);
}

.rotta-file-chip--sheet {
  --doc-tint: var(--teal-9);
  --doc-ink: var(--teal-11);
}

.rotta-file-chip--slides {
  --doc-tint: var(--amber-9);
  --doc-ink: var(--amber-11);
}

.rotta-file-chip__open {
  display: flex;
  flex: 1 1 auto;
  min-width: 0;
  align-items: center;
  gap: 0.5rem;
  padding: 0;
  color: inherit;
  text-align: start;
  text-decoration: none;
  background: none;
  border: 0;
  border-radius: 6px;
  cursor: pointer;
}

.rotta-file-chip__icon {
  display: grid;
  flex: 0 0 auto;
  width: 1.875rem;
  height: 2.125rem;
  place-items: center;
  color: rgb(var(--doc-ink));
  background: rgb(var(--doc-tint) / 0.14);
  border-radius: 5px;
}

.rotta-file-chip__body {
  display: flex;
  min-width: 0;
  flex-direction: column;
}

.rotta-file-chip__name {
  overflow: hidden;
  font-size: 0.8125rem;
  line-height: 1.25;
  white-space: nowrap;
  text-overflow: ellipsis;
}

.rotta-file-chip__info {
  color: rgb(var(--slate-10));
  font-size: 11px;
  font-variant-numeric: tabular-nums;
}

.rotta-file-chip__download {
  display: grid;
  flex: 0 0 auto;
  width: 2.25rem;
  height: 2.25rem;
  place-items: center;
  color: rgb(var(--slate-11));
  border-radius: 999px;
  transition: background-color 150ms var(--mac-ease, ease);
}

.rotta-file-chip__download:hover {
  color: rgb(var(--slate-12));
  background: var(--mac-hover);
}

.rotta-file-chip__open:focus-visible,
.rotta-file-chip__download:focus-visible {
  outline: 2px solid var(--mac-focus);
  outline-offset: 2px;
}
</style>
