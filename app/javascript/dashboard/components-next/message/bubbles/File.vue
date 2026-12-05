<script setup>
import { computed, onBeforeUnmount, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';

import { useMessageContext } from '../provider.js';
import BaseBubble from './Base.vue';
import Icon from 'next/icon/Icon.vue';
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
  const parts = fileName.value.split('.');
  return parts.length > 1 ? parts.pop().toLowerCase() : '';
});

// Same colour language as WhatsApp's document badges.
const BADGE_TONES = {
  pdf: 'rotta-doc__badge--pdf',
  doc: 'rotta-doc__badge--doc',
  docx: 'rotta-doc__badge--doc',
  xls: 'rotta-doc__badge--sheet',
  xlsx: 'rotta-doc__badge--sheet',
  csv: 'rotta-doc__badge--sheet',
  ppt: 'rotta-doc__badge--slides',
  pptx: 'rotta-doc__badge--slides',
};
const badgeTone = computed(() => BADGE_TONES[extension.value] || '');

const formatSize = bytes => {
  if (!bytes) return '';
  if (bytes < 1024) return `${bytes} B`;
  if (bytes < 1024 * 1024) return `${Math.round(bytes / 1024)} kB`;
  return `${(bytes / (1024 * 1024)).toFixed(1).replace('.', ',')} MB`;
};

const details = computed(() =>
  [extension.value.toUpperCase(), formatSize(attachment.value.fileSize)]
    .filter(Boolean)
    .join(' • ')
);

const PDF_COPY = Object.freeze({
  badge: 'PDF',
  download: 'Baixar',
  close: 'Fechar visualização',
  loading: 'Carregando o PDF…',
  error: 'Não foi possível carregar a visualização deste PDF.',
  retry: 'Tentar de novo',
});

// PDFs open in a viewer inside the page instead of downloading.
const isPdf = computed(() => extension.value === 'pdf');
const isPreviewOpen = ref(false);
const previewState = ref('idle');
const previewSrc = ref('');
let objectUrl = '';

// Same-origin links let `download` save the file instead of opening a tab.
const fileUrl = computed(() => sameOriginStorageUrl(url.value));

const releasePreview = () => {
  if (objectUrl) URL.revokeObjectURL(objectUrl);
  objectUrl = '';
  previewSrc.value = '';
};

const loadPreview = async () => {
  previewState.value = 'loading';
  try {
    const response = await fetch(fileUrl.value, {
      credentials: 'same-origin',
    });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    const blob = await response.blob();
    if (!isPreviewOpen.value) return;
    objectUrl = URL.createObjectURL(
      new Blob([blob], { type: 'application/pdf' })
    );
    previewSrc.value = objectUrl;
    previewState.value = 'ready';
  } catch {
    previewState.value = 'error';
  }
};

const openPreview = () => {
  if (!url.value) return;
  isPreviewOpen.value = true;
  loadPreview();
};

const closePreview = () => {
  isPreviewOpen.value = false;
  previewState.value = 'idle';
  releasePreview();
};

const onKeydown = event => {
  if (event.key === 'Escape') closePreview();
};

watch(isPreviewOpen, open => {
  if (open) window.addEventListener('keydown', onKeydown);
  else window.removeEventListener('keydown', onKeydown);
});

onBeforeUnmount(() => {
  window.removeEventListener('keydown', onKeydown);
  releasePreview();
});
</script>

<template>
  <BaseBubble class="p-1" data-bubble-name="document">
    <div v-if="isPdf" class="rotta-doc">
      <button
        type="button"
        class="rotta-doc__open"
        :title="`Visualizar ${fileName}`"
        @click="openPreview"
      >
        <span class="rotta-doc__badge" :class="badgeTone" aria-hidden="true">
          {{ PDF_COPY.badge }}
        </span>
        <span class="rotta-doc__body">
          <span class="rotta-doc__name">{{ fileName }}</span>
          <span v-if="details" class="rotta-doc__info">{{ details }}</span>
        </span>
      </button>
      <a
        :href="fileUrl"
        :download="fileName"
        target="_blank"
        rel="noreferrer noopener nofollow"
        class="rotta-doc__download"
        :title="`${$t('CONVERSATION.DOWNLOAD')} ${fileName}`"
        :aria-label="`${$t('CONVERSATION.DOWNLOAD')} ${fileName}`"
      >
        <Icon icon="i-lucide-arrow-down-to-line" class="size-4" />
      </a>
    </div>
    <a
      v-else
      :href="fileUrl"
      target="_blank"
      rel="noreferrer noopener nofollow"
      class="rotta-doc"
      :title="`${$t('CONVERSATION.DOWNLOAD')} ${fileName}`"
    >
      <span class="rotta-doc__badge" :class="badgeTone" aria-hidden="true">
        {{ extension.slice(0, 4) || 'DOC' }}
      </span>
      <span class="rotta-doc__body">
        <span class="rotta-doc__name">{{ fileName }}</span>
        <span v-if="details" class="rotta-doc__info">{{ details }}</span>
      </span>
      <span class="rotta-doc__download" aria-hidden="true">
        <Icon icon="i-lucide-arrow-down-to-line" class="size-4" />
      </span>
    </a>

    <Teleport to="body">
      <div
        v-if="isPreviewOpen"
        class="rotta-pdf"
        role="dialog"
        aria-modal="true"
        :aria-label="`Visualização de ${fileName}`"
        @click.self="closePreview"
      >
        <div class="rotta-pdf__sheet">
          <header class="rotta-pdf__header">
            <span class="rotta-pdf__badge" aria-hidden="true">
              {{ PDF_COPY.badge }}
            </span>
            <span class="rotta-pdf__title">
              <span class="rotta-pdf__name">{{ fileName }}</span>
              <span v-if="details" class="rotta-pdf__info">{{ details }}</span>
            </span>
            <a
              :href="fileUrl"
              :download="fileName"
              target="_blank"
              rel="noreferrer noopener nofollow"
              class="rotta-pdf__action"
            >
              <Icon icon="i-lucide-arrow-down-to-line" class="size-4" />
              <span>{{ PDF_COPY.download }}</span>
            </a>
            <button
              type="button"
              class="rotta-pdf__close"
              :aria-label="PDF_COPY.close"
              @click="closePreview"
            >
              <Icon icon="i-lucide-x" class="size-5" />
            </button>
          </header>
          <div class="rotta-pdf__body">
            <iframe
              v-if="previewState === 'ready'"
              :src="previewSrc"
              :title="fileName"
              class="rotta-pdf__frame"
            />
            <div v-else-if="previewState === 'error'" class="rotta-pdf__status">
              <Icon icon="i-lucide-file-x" class="size-8" />
              <p>{{ PDF_COPY.error }}</p>
              <button
                type="button"
                class="rotta-pdf__retry"
                @click="loadPreview"
              >
                {{ PDF_COPY.retry }}
              </button>
            </div>
            <div v-else class="rotta-pdf__status">
              <Icon icon="i-lucide-loader-circle" class="size-7 animate-spin" />
              <p>{{ PDF_COPY.loading }}</p>
            </div>
          </div>
        </div>
      </div>
    </Teleport>
  </BaseBubble>
</template>

<style scoped>
.rotta-doc {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  box-sizing: border-box;
  width: 18.5rem;
  max-width: 100%;
  padding: 0.625rem 0.75rem 0.625rem 0.625rem;
  color: #111b21;
  text-decoration: none;
  background: rgb(11 20 26 / 0.045);
  border-radius: 9px;
  transition: background-color 120ms ease;
}

.rotta-doc:hover {
  background: rgb(11 20 26 / 0.08);
}

.rotta-doc:focus-visible {
  outline: 2px solid #2781f6;
  outline-offset: 2px;
}

.rotta-doc__badge {
  display: grid;
  flex: 0 0 auto;
  width: 2.125rem;
  height: 2.625rem;
  place-items: center;
  color: #fff;
  font-size: 0.5625rem;
  font-weight: 700;
  text-transform: uppercase;
  background: #8696a0;
  border-radius: 5px;
  box-shadow: inset 0 -2px 0 rgb(0 0 0 / 0.12);
}

.rotta-doc__badge--pdf {
  background: #e5483f;
}

.rotta-doc__badge--doc {
  background: #2b6fdc;
}

.rotta-doc__badge--sheet {
  background: #1f8f4e;
}

.rotta-doc__badge--slides {
  background: #e0751f;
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
  color: #667781;
  font-size: 0.6875rem;
  font-variant-numeric: tabular-nums;
}

.rotta-doc__download {
  display: grid;
  flex: 0 0 auto;
  width: 2rem;
  height: 2rem;
  place-items: center;
  color: #54656f;
  border: 1px solid rgb(11 20 26 / 0.15);
  border-radius: 999px;
  transition:
    background-color 120ms ease,
    color 120ms ease;
}

.rotta-doc:hover .rotta-doc__download {
  color: #111b21;
  background: #fff;
}

/* PDF card: the body opens the viewer, the circle downloads. */
.rotta-doc__open {
  display: flex;
  flex: 1 1 auto;
  min-width: 0;
  align-items: center;
  gap: 0.75rem;
  padding: 0;
  color: inherit;
  text-align: start;
  background: none;
  border: 0;
  cursor: zoom-in;
}

.rotta-doc__open:focus-visible,
a.rotta-doc__download:focus-visible {
  outline: 2px solid #2781f6;
  outline-offset: 2px;
  border-radius: 6px;
}

a.rotta-doc__download {
  text-decoration: none;
}

a.rotta-doc__download:hover {
  color: #111b21;
  background: #fff;
}

.rotta-pdf {
  position: fixed;
  inset: 0;
  z-index: 10000;
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 1.5rem;
  background: rgb(11 20 26 / 0.62);
  animation: rotta-pdf-fade 140ms ease-out;
}

.rotta-pdf__sheet {
  display: flex;
  flex-direction: column;
  width: min(62rem, 100%);
  height: min(56rem, 100%);
  overflow: hidden;
  background: #fff;
  border-radius: 14px;
  box-shadow: 0 24px 64px rgb(11 20 26 / 0.35);
  animation: rotta-pdf-rise 160ms ease-out;
}

.rotta-pdf__header {
  display: flex;
  flex: 0 0 auto;
  align-items: center;
  gap: 0.75rem;
  padding: 0.75rem 0.75rem 0.75rem 1rem;
  border-bottom: 1px solid rgb(11 20 26 / 0.08);
}

.rotta-pdf__badge {
  display: grid;
  flex: 0 0 auto;
  width: 1.875rem;
  height: 2.25rem;
  place-items: center;
  color: #fff;
  font-size: 0.5rem;
  font-weight: 700;
  background: #e5483f;
  border-radius: 5px;
}

.rotta-pdf__title {
  display: flex;
  flex: 1 1 auto;
  min-width: 0;
  flex-direction: column;
}

.rotta-pdf__name {
  overflow: hidden;
  color: #111b21;
  font-size: 0.9375rem;
  font-weight: 600;
  white-space: nowrap;
  text-overflow: ellipsis;
}

.rotta-pdf__info {
  color: #667781;
  font-size: 0.75rem;
}

.rotta-pdf__action {
  display: inline-flex;
  flex: 0 0 auto;
  align-items: center;
  gap: 0.375rem;
  height: 2.25rem;
  padding: 0 0.875rem;
  color: #111b21;
  font-size: 0.8125rem;
  font-weight: 600;
  text-decoration: none;
  border: 1px solid rgb(11 20 26 / 0.15);
  border-radius: 999px;
}

.rotta-pdf__action:hover {
  background: rgb(11 20 26 / 0.05);
}

.rotta-pdf__close {
  display: grid;
  flex: 0 0 auto;
  width: 2.25rem;
  height: 2.25rem;
  place-items: center;
  color: #54656f;
  background: none;
  border: 0;
  border-radius: 999px;
}

.rotta-pdf__close:hover {
  color: #111b21;
  background: rgb(11 20 26 / 0.06);
}

.rotta-pdf__action:focus-visible,
.rotta-pdf__close:focus-visible,
.rotta-pdf__retry:focus-visible {
  outline: 2px solid #2781f6;
  outline-offset: 2px;
}

.rotta-pdf__body {
  position: relative;
  flex: 1 1 auto;
  min-height: 0;
  background: #e9edef;
}

.rotta-pdf__frame {
  display: block;
  width: 100%;
  height: 100%;
  border: 0;
}

.rotta-pdf__status {
  display: flex;
  height: 100%;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 0.75rem;
  color: #54656f;
  font-size: 0.875rem;
}

.rotta-pdf__retry {
  height: 2.25rem;
  padding: 0 1rem;
  color: #fff;
  font-weight: 600;
  background: #2781f6;
  border: 0;
  border-radius: 999px;
}

@media (max-width: 640px) {
  .rotta-pdf {
    padding: 0;
  }

  .rotta-pdf__sheet {
    width: 100%;
    height: 100%;
    border-radius: 0;
  }

  .rotta-pdf__action span {
    display: none;
  }
}

@keyframes rotta-pdf-fade {
  from {
    opacity: 0;
  }
}

@keyframes rotta-pdf-rise {
  from {
    opacity: 0;
    transform: translateY(8px) scale(0.985);
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-pdf,
  .rotta-pdf__sheet {
    animation: none;
  }
}
</style>
