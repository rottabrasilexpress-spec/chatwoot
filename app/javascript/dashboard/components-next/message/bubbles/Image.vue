<script setup>
import { ref, computed, onMounted } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';
import { useLoadWithRetry } from 'dashboard/composables/loadWithRetry';
import BaseBubble from './Base.vue';
import Icon from 'next/icon/Icon.vue';
import { useSnakeCase } from 'dashboard/composables/useTransformKeys';
import { useMessageContext } from '../provider.js';
import { downloadFile } from '@chatwoot/utils';
import { sameOriginStorageUrl } from 'dashboard/helper/URLHelper';

import GalleryView from 'dashboard/components/widgets/conversation/components/GalleryView.vue';

const { t } = useI18n();

const { filteredCurrentChatAttachments, attachments } = useMessageContext();

const attachment = computed(() => {
  return attachments.value[0];
});

const { isLoaded, hasError, loadWithRetry } = useLoadWithRetry();

const showGallery = ref(false);
const isDownloading = ref(false);

// WhatsApp media bubble: the picture keeps its shape inside a 330px box, and
// that box is drawn before the file arrives, so the thread never jumps.
const MAX_SIZE = 330;
const frameStyle = computed(() => {
  const { width, height } = attachment.value || {};
  let ratio = width && height ? width / height : 4 / 3;
  ratio = Math.min(2.4, Math.max(0.55, ratio));
  const boxWidth = Math.round(Math.min(MAX_SIZE, MAX_SIZE * ratio));
  return {
    width: `${boxWidth}px`,
    maxWidth: '100%',
    aspectRatio: `${ratio}`,
  };
});

const placeholderUrl = computed(() => attachment.value?.thumbUrl || '');

onMounted(() => {
  if (attachment.value?.dataUrl) {
    loadWithRetry(attachment.value.dataUrl);
  }
});

const downloadAttachment = async () => {
  const { fileType, dataUrl, extension } = attachment.value;
  try {
    isDownloading.value = true;
    await downloadFile({
      url: sameOriginStorageUrl(dataUrl),
      type: fileType,
      extension,
    });
  } catch (error) {
    useAlert(t('GALLERY_VIEW.ERROR_DOWNLOADING'));
  } finally {
    isDownloading.value = false;
  }
};

const handleImageError = () => {
  hasError.value = true;
};

const openGallery = () => {
  if (!hasError.value) showGallery.value = true;
};
</script>

<template>
  <BaseBubble
    class="overflow-hidden p-1"
    data-bubble-name="image"
    @click="openGallery"
  >
    <div
      v-if="hasError"
      class="flex items-center gap-1.5 px-2 py-3 text-center rounded-[10px] bg-n-slate-3"
    >
      <Icon icon="i-lucide-image-off" class="text-n-slate-10" />
      <p class="mb-0 text-n-slate-11">
        {{ $t('COMPONENTS.MEDIA.IMAGE_UNAVAILABLE') }}
      </p>
    </div>
    <div
      v-else
      class="rotta-photo group skip-context-menu"
      :class="{ 'is-loaded': isLoaded }"
      :style="frameStyle"
      role="button"
      tabindex="0"
      :aria-label="t('ROTTA_MESSAGE.OPEN_PHOTO')"
      @keydown.enter.prevent="openGallery"
      @keydown.space.prevent="openGallery"
    >
      <span
        v-if="!isLoaded"
        class="rotta-photo__placeholder"
        :style="
          placeholderUrl ? { backgroundImage: `url(${placeholderUrl})` } : {}
        "
        aria-hidden="true"
      />
      <img
        v-if="isLoaded"
        class="rotta-photo__img skip-context-menu"
        :src="attachment.dataUrl"
        :width="attachment.width"
        :height="attachment.height"
        :alt="attachment.fallbackTitle || t('ROTTA_MESSAGE.IMAGE_ALT')"
        decoding="async"
        @error="handleImageError"
      />
      <button
        type="button"
        class="rotta-photo__download"
        :aria-label="t('ROTTA_MESSAGE.GALLERY.DOWNLOAD')"
        :title="t('ROTTA_MESSAGE.GALLERY.DOWNLOAD')"
        :disabled="isDownloading"
        @click.stop="downloadAttachment"
      >
        <span
          :class="
            isDownloading
              ? 'i-lucide-loader-circle animate-spin'
              : 'i-lucide-arrow-down-to-line'
          "
          class="size-4"
          aria-hidden="true"
        />
      </button>
    </div>
  </BaseBubble>
  <GalleryView
    v-if="showGallery"
    v-model:show="showGallery"
    :attachment="useSnakeCase(attachment)"
    :all-attachments="filteredCurrentChatAttachments"
    @error="handleImageError"
    @close="() => (showGallery = false)"
  />
</template>

<style scoped>
.rotta-photo {
  position: relative;
  display: block;
  max-height: 330px;
  overflow: hidden;
  background: rgb(var(--slate-4));
  border-radius: 10px;
  cursor: zoom-in;
}

.rotta-photo:focus-visible {
  outline: 2px solid var(--mac-focus);
  outline-offset: 2px;
}

/* While loading: the thumbnail blurred, or a calm neutral shimmer-free box. */
.rotta-photo__placeholder {
  position: absolute;
  inset: -12px;
  background-position: center;
  background-size: cover;
  filter: blur(14px);
}

.rotta-photo__img {
  display: block;
  width: 100%;
  height: 100%;
  object-fit: cover;
  animation: rotta-photo-in 150ms var(--mac-ease, ease-out);
}

.rotta-photo__download {
  position: absolute;
  top: 0.375rem;
  inset-inline-end: 0.375rem;
  z-index: 2;
  display: grid;
  width: 2rem;
  height: 2rem;
  place-items: center;
  color: #fff;
  background: rgb(0 0 0 / 0.4);
  border: 0;
  border-radius: 999px;
  opacity: 0;
  transition: opacity 150ms var(--mac-ease, ease);
}

.rotta-photo:hover .rotta-photo__download,
.rotta-photo__download:focus-visible {
  opacity: 1;
}

.rotta-photo__download:focus-visible {
  outline: 2px solid #fff;
  outline-offset: 1px;
}

@media (hover: none) {
  .rotta-photo__download {
    display: none;
  }
}

@keyframes rotta-photo-in {
  from {
    opacity: 0;
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-photo__img {
    animation: none;
  }

  .rotta-photo__download {
    transition: none;
  }
}
</style>
