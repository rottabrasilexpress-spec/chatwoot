<script setup>
import { onBeforeUnmount, ref, shallowRef, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'next/icon/Icon.vue';
import { countPdfPages } from '../helpers/rottaMessageUi';
import { drawsPdfInPage } from 'dashboard/helper/pdfViewer';
import { rememberPdfPages } from './pdfPages.js';
import PdfPages from './PdfPages.vue';

// In-app PDF viewer (WhatsApp's document preview): a dark scrim, the file in
// the browser's own PDF viewer, download and "open original".
const props = defineProps({
  url: { type: String, required: true },
  fileName: { type: String, default: '' },
  meta: { type: String, default: '' },
});

const open = defineModel('open', { type: Boolean, default: false });

const { t } = useI18n();
const state = ref('idle');
const previewSrc = ref('');
// Set instead of previewSrc where the browser does not show a PDF in a page.
const pagesFile = shallowRef(null);
const closeButton = ref(null);
let objectUrl = '';
// Each load gets a token; closing or reopening bumps it and aborts the
// fetch, so a slow first load can neither leak its URL nor replace a newer
// result.
let loadToken = 0;
let controller = null;

const cancelLoad = () => {
  loadToken += 1;
  controller?.abort();
  controller = null;
};

const release = () => {
  if (objectUrl) URL.revokeObjectURL(objectUrl);
  objectUrl = '';
  previewSrc.value = '';
  pagesFile.value = null;
};

const load = async () => {
  cancelLoad();
  const token = loadToken;
  const ownController =
    typeof AbortController === 'function' ? new AbortController() : null;
  controller = ownController;
  const isCurrent = () => token === loadToken && open.value;
  release();
  state.value = 'loading';
  try {
    const response = await fetch(props.url, {
      credentials: 'same-origin',
      signal: ownController?.signal,
    });
    if (!response.ok) throw new Error(`HTTP ${response.status}`);
    const blob = await response.blob();
    if (!isCurrent()) return;
    // The page count is free once the file is here.
    Promise.resolve()
      .then(() => blob.slice(0, 4 * 1024 * 1024).arrayBuffer())
      .then(buffer => {
        const text = new TextDecoder('latin1').decode(buffer);
        rememberPdfPages(props.url, countPdfPages(text));
      })
      .catch(() => {});
    release();
    if (drawsPdfInPage()) {
      objectUrl = URL.createObjectURL(
        new Blob([blob], { type: 'application/pdf' })
      );
      previewSrc.value = objectUrl;
    } else {
      pagesFile.value = blob;
    }
    state.value = 'ready';
  } catch {
    if (isCurrent()) state.value = 'error';
  } finally {
    if (controller === ownController) controller = null;
  }
};

const close = () => {
  open.value = false;
};

const onKeydown = event => {
  if (event.key === 'Escape') {
    event.stopPropagation();
    close();
  }
};

watch(
  open,
  isOpen => {
    if (isOpen) {
      window.addEventListener('keydown', onKeydown, true);
      load();
      setTimeout(() => closeButton.value?.focus(), 0);
    } else {
      window.removeEventListener('keydown', onKeydown, true);
      cancelLoad();
      state.value = 'idle';
      release();
    }
  },
  { immediate: true }
);

onBeforeUnmount(() => {
  window.removeEventListener('keydown', onKeydown, true);
  cancelLoad();
  release();
});
</script>

<template>
  <Teleport to="body">
    <div
      v-if="open"
      class="rotta-pdf"
      role="dialog"
      aria-modal="true"
      :aria-label="t('ROTTA_MESSAGE.DOCUMENT.PREVIEW', { name: fileName })"
      @click.self="close"
    >
      <div class="rotta-pdf__sheet">
        <header class="rotta-pdf__header">
          <span class="rotta-pdf__badge" aria-hidden="true">
            <span class="i-lucide-file-text size-4" />
          </span>
          <span class="rotta-pdf__title">
            <span class="rotta-pdf__name">{{ fileName }}</span>
            <span v-if="meta" class="rotta-pdf__info">{{ meta }}</span>
          </span>
          <a
            :href="url"
            target="_blank"
            rel="noreferrer noopener nofollow"
            class="rotta-pdf__icon-btn"
            :title="t('ROTTA_MESSAGE.DOCUMENT.OPEN_ORIGINAL')"
            :aria-label="t('ROTTA_MESSAGE.DOCUMENT.OPEN_ORIGINAL')"
          >
            <span class="i-lucide-external-link size-4" />
          </a>
          <a
            :href="url"
            :download="fileName"
            target="_blank"
            rel="noreferrer noopener nofollow"
            class="rotta-pdf__action"
          >
            <span class="i-lucide-arrow-down-to-line size-4" />
            <span>{{ t('ROTTA_MESSAGE.DOCUMENT.DOWNLOAD_SHORT') }}</span>
          </a>
          <button
            ref="closeButton"
            type="button"
            class="rotta-pdf__icon-btn"
            :aria-label="t('ROTTA_MESSAGE.DOCUMENT.CLOSE')"
            :title="t('ROTTA_MESSAGE.DOCUMENT.CLOSE')"
            @click="close"
          >
            <span class="i-lucide-x size-5" />
          </button>
        </header>
        <div class="rotta-pdf__body">
          <PdfPages v-if="pagesFile" :blob="pagesFile" />
          <iframe
            v-else-if="state === 'ready'"
            :src="previewSrc"
            :title="fileName"
            class="rotta-pdf__frame"
          />
          <div v-else-if="state === 'error'" class="rotta-pdf__status">
            <Icon icon="i-lucide-file-x" class="size-8" />
            <p>{{ t('ROTTA_MESSAGE.DOCUMENT.ERROR') }}</p>
            <button type="button" class="rotta-pdf__retry" @click="load">
              {{ t('ROTTA_MESSAGE.DOCUMENT.RETRY') }}
            </button>
          </div>
          <div v-else class="rotta-pdf__status">
            <Icon icon="i-lucide-loader-circle" class="size-7 animate-spin" />
            <p>{{ t('ROTTA_MESSAGE.DOCUMENT.LOADING') }}</p>
          </div>
        </div>
      </div>
    </div>
  </Teleport>
</template>

<style scoped>
.rotta-pdf {
  position: fixed;
  inset: 0;
  z-index: 10000;
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 1.5rem;
  background: rgb(10 10 10 / 0.72);
  animation: rotta-pdf-fade 150ms var(--mac-ease, ease-out);
}

.rotta-pdf__sheet {
  display: flex;
  flex-direction: column;
  width: min(62rem, 100%);
  height: min(56rem, 100%);
  overflow: hidden;
  color: rgb(var(--slate-12));
  background: rgb(var(--solid-1));
  border-radius: var(--mac-radius-card, 12px);
  box-shadow: var(--mac-shadow-pop);
  animation: rotta-pdf-rise 150ms var(--mac-ease, ease-out);
}

.rotta-pdf__header {
  display: flex;
  flex: 0 0 auto;
  align-items: center;
  gap: 0.5rem;
  padding: 0.625rem 0.625rem 0.625rem 0.875rem;
  border-bottom: 1px solid var(--mac-hairline);
}

.rotta-pdf__badge {
  display: grid;
  flex: 0 0 auto;
  width: 2rem;
  height: 2rem;
  place-items: center;
  color: rgb(var(--ruby-11));
  background: rgb(var(--ruby-9) / 0.12);
  border-radius: var(--mac-radius-control, 7px);
}

.rotta-pdf__title {
  display: flex;
  flex: 1 1 auto;
  min-width: 0;
  flex-direction: column;
  margin-inline-start: 0.25rem;
}

.rotta-pdf__name {
  overflow: hidden;
  font-size: 0.9375rem;
  font-weight: 600;
  white-space: nowrap;
  text-overflow: ellipsis;
}

.rotta-pdf__info {
  color: rgb(var(--slate-10));
  font-size: 0.75rem;
  font-variant-numeric: tabular-nums;
}

.rotta-pdf__action,
.rotta-pdf__icon-btn {
  display: inline-flex;
  flex: 0 0 auto;
  align-items: center;
  justify-content: center;
  gap: 0.375rem;
  height: 2.25rem;
  color: rgb(var(--slate-11));
  font-size: 0.8125rem;
  font-weight: 600;
  text-decoration: none;
  background: transparent;
  border: 0;
  border-radius: var(--mac-radius-control, 7px);
  transition: background-color 150ms var(--mac-ease, ease);
}

.rotta-pdf__action {
  padding: 0 0.75rem;
  color: rgb(var(--slate-12));
  box-shadow: inset 0 0 0 1px var(--mac-hairline);
}

.rotta-pdf__icon-btn {
  width: 2.25rem;
}

.rotta-pdf__action:hover,
.rotta-pdf__icon-btn:hover {
  color: rgb(var(--slate-12));
  background: var(--mac-hover);
}

.rotta-pdf__action:active,
.rotta-pdf__icon-btn:active {
  background: var(--mac-press);
}

.rotta-pdf__action:focus-visible,
.rotta-pdf__icon-btn:focus-visible,
.rotta-pdf__retry:focus-visible {
  outline: 2px solid var(--mac-focus);
  outline-offset: 2px;
}

.rotta-pdf__body {
  position: relative;
  flex: 1 1 auto;
  min-height: 0;
  background: rgb(var(--slate-3));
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
  color: rgb(var(--slate-11));
  font-size: 0.875rem;
}

.rotta-pdf__retry {
  height: 2.25rem;
  padding: 0 1rem;
  color: #fff;
  font-weight: 600;
  background: rgb(var(--brand));
  border: 0;
  border-radius: var(--mac-radius-control, 7px);
}

@media (max-width: 767px) {
  .rotta-pdf {
    padding: 0;
  }

  .rotta-pdf__sheet {
    width: 100%;
    height: 100%;
    border-radius: 0;
  }

  .rotta-pdf__action span:last-child {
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
    transform: translateY(2px);
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-pdf,
  .rotta-pdf__sheet {
    animation: none;
  }
}
</style>
