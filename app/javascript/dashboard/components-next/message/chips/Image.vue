<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import Icon from 'next/icon/Icon.vue';
import { useSnakeCase } from 'dashboard/composables/useTransformKeys';
import { useMessageContext } from '../provider.js';

import GalleryView from 'dashboard/components/widgets/conversation/components/GalleryView.vue';

const props = defineProps({
  attachment: {
    type: Object,
    required: true,
  },
});
const { t } = useI18n();
const hasError = ref(false);
const isLoaded = ref(false);
const showGallery = ref(false);

const { filteredCurrentChatAttachments } = useMessageContext();

// Same frame as the single-photo bubble: shape known up front, max 330px.
const MAX_SIZE = 330;
const frameStyle = computed(() => {
  const { width, height } = props.attachment;
  let ratio = width && height ? width / height : 4 / 3;
  ratio = Math.min(2.4, Math.max(0.55, ratio));
  const boxWidth = Math.round(Math.min(MAX_SIZE, MAX_SIZE * ratio));
  return { width: `${boxWidth}px`, maxWidth: '100%', aspectRatio: `${ratio}` };
});

const handleError = () => {
  hasError.value = true;
};

const open = () => {
  if (!hasError.value) showGallery.value = true;
};
</script>

<template>
  <div
    class="rotta-media-image skip-context-menu"
    :class="{ 'is-loaded': isLoaded }"
    :style="frameStyle"
    role="button"
    tabindex="0"
    :aria-label="t('ROTTA_MESSAGE.OPEN_PHOTO')"
    @click.stop="open"
    @keydown.enter.prevent="open"
    @keydown.space.prevent="open"
  >
    <div
      v-if="hasError"
      class="flex flex-col items-center justify-center gap-1 text-xs text-center size-full text-n-slate-11"
    >
      <Icon icon="i-lucide-image-off" class="text-n-slate-10" />
      {{ $t('COMPONENTS.MEDIA.LOADING_FAILED') }}
    </div>
    <img
      v-else
      class="skip-context-menu"
      :src="attachment.dataUrl"
      :alt="attachment.fallbackTitle || t('ROTTA_MESSAGE.IMAGE_ALT')"
      loading="lazy"
      decoding="async"
      @load="isLoaded = true"
      @error="handleError"
    />
  </div>
  <GalleryView
    v-if="showGallery"
    v-model:show="showGallery"
    :attachment="useSnakeCase(attachment)"
    :all-attachments="filteredCurrentChatAttachments"
    @error="handleError"
    @close="() => (showGallery = false)"
  />
</template>

<style scoped>
.rotta-media-image {
  position: relative;
  max-width: 100%;
  max-height: 330px;
  overflow: hidden;
  background: rgb(var(--slate-4));
  border-radius: 10px;
  cursor: zoom-in;
}

.rotta-media-image img {
  display: block;
  width: 100%;
  height: 100%;
  object-fit: cover;
  opacity: 0;
  transition: opacity 150ms var(--mac-ease, ease);
}

.rotta-media-image.is-loaded img {
  opacity: 1;
}

.rotta-media-image:focus-visible {
  outline: 2px solid var(--mac-focus);
  outline-offset: 2px;
}

@media (prefers-reduced-motion: reduce) {
  .rotta-media-image img {
    transition: none;
  }
}
</style>
