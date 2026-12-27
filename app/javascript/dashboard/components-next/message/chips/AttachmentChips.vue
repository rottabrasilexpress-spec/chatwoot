<script setup>
import { computed, ref, useAttrs } from 'vue';
import { useI18n } from 'vue-i18n';

import ImageChip from 'next/message/chips/Image.vue';
import VideoChip from 'next/message/chips/Video.vue';
import AudioChip from 'next/message/chips/Audio.vue';
import FileChip from 'next/message/chips/File.vue';
import { useMessageContext } from '../provider.js';
import { useSnakeCase } from 'dashboard/composables/useTransformKeys';
import { albumLayout } from '../helpers/rottaMessageUi';
import GalleryView from 'dashboard/components/widgets/conversation/components/GalleryView.vue';

import { ATTACHMENT_TYPES } from '../constants';

/**
 * @typedef {Object} Attachment
 * @property {number} id - Unique identifier for the attachment
 * @property {number} messageId - ID of the associated message
 * @property {'image'|'audio'|'video'|'file'|'location'|'fallback'|'share'|'story_mention'|'contact'|'ig_reel'} fileType - Type of the attachment (file or image)
 * @property {number} accountId - ID of the associated account
 * @property {string|null} extension - File extension
 * @property {string} dataUrl - URL to access the full attachment data
 * @property {string} thumbUrl - URL to access the thumbnail version
 * @property {number} fileSize - Size of the file in bytes
 * @property {number|null} width - Width of the image if applicable
 * @property {number|null} height - Height of the image if applicable
 */
const props = defineProps({
  attachments: {
    type: Array,
    default: () => [],
  },
  // 'media' = photos and videos, 'other' = voice notes and files, 'all'.
  only: {
    type: String,
    default: 'all',
    validator: value => ['all', 'media', 'other'].includes(value),
  },
});

defineOptions({
  inheritAttrs: false,
});

const attrs = useAttrs();
const { t } = useI18n();
const { orientation, filteredCurrentChatAttachments } = useMessageContext();

const classToApply = computed(() => {
  const baseClasses = [attrs.class, 'flex', 'flex-wrap'];

  if (orientation.value === 'right') {
    baseClasses.push('justify-end');
  }

  return baseClasses;
});

const showMedia = computed(() => props.only !== 'other');
const showOther = computed(() => props.only !== 'media');

const allAttachments = computed(() => {
  return Array.isArray(props.attachments) ? props.attachments : [];
});

const images = computed(() =>
  allAttachments.value.filter(
    attachment => attachment.fileType === ATTACHMENT_TYPES.IMAGE
  )
);

const videos = computed(() =>
  allAttachments.value.filter(
    attachment => attachment.fileType === ATTACHMENT_TYPES.VIDEO
  )
);

// Two or more photos of one message become a WhatsApp album.
const isAlbum = computed(() => images.value.length > 1);
const album = computed(() => albumLayout(images.value.length));
const albumTiles = computed(() => images.value.slice(0, album.value.tiles));

const recordings = computed(() => {
  return allAttachments.value.filter(
    attachment => attachment.fileType === ATTACHMENT_TYPES.AUDIO
  );
});

const files = computed(() => {
  return allAttachments.value.filter(
    attachment => attachment.fileType === ATTACHMENT_TYPES.FILE
  );
});

const galleryAttachment = ref(null);
const showGallery = ref(false);
const openAlbumAt = attachment => {
  galleryAttachment.value = useSnakeCase(attachment);
  showGallery.value = true;
};
const closeGallery = () => {
  showGallery.value = false;
  galleryAttachment.value = null;
};
</script>

<template>
  <template v-if="showMedia">
    <div
      v-if="isAlbum"
      class="rotta-album"
      :class="[attrs.class, `rotta-album--${album.tiles}`]"
      role="group"
      :aria-label="t('ROTTA_MESSAGE.ALBUM_LABEL', { count: images.length })"
    >
      <button
        v-for="(attachment, index) in albumTiles"
        :key="attachment.id"
        type="button"
        class="rotta-album__tile skip-context-menu"
        :aria-label="
          album.hidden && index === albumTiles.length - 1
            ? t('ROTTA_MESSAGE.ALBUM_MORE', { count: album.hidden })
            : t('ROTTA_MESSAGE.OPEN_PHOTO')
        "
        @click.stop="openAlbumAt(attachment)"
      >
        <img
          :src="attachment.thumbUrl || attachment.dataUrl"
          :alt="t('ROTTA_MESSAGE.IMAGE_ALT')"
          class="skip-context-menu"
          loading="lazy"
          decoding="async"
        />
        <span
          v-if="album.hidden && index === albumTiles.length - 1"
          class="rotta-album__more"
          aria-hidden="true"
        >
          +{{ album.hidden }}
        </span>
      </button>
    </div>
    <div
      v-else-if="images.length"
      class="rotta-media-stack"
      :class="classToApply"
    >
      <ImageChip
        v-for="attachment in images"
        :key="attachment.id"
        :attachment="attachment"
      />
    </div>
    <div v-if="videos.length" class="rotta-media-stack" :class="classToApply">
      <VideoChip
        v-for="attachment in videos"
        :key="attachment.id"
        :attachment="attachment"
      />
    </div>
  </template>
  <template v-if="showOther">
    <div v-if="recordings.length" :class="classToApply">
      <div v-for="attachment in recordings" :key="attachment.id">
        <AudioChip class="text-n-slate-12" :attachment="attachment" />
      </div>
    </div>
    <div v-if="files.length" class="flex-col" :class="classToApply">
      <FileChip
        v-for="attachment in files"
        :key="attachment.id"
        :attachment="attachment"
      />
    </div>
  </template>
  <GalleryView
    v-if="showGallery && galleryAttachment"
    v-model:show="showGallery"
    :attachment="galleryAttachment"
    :all-attachments="filteredCurrentChatAttachments"
    @close="closeGallery"
  />
</template>

<style scoped>
.rotta-media-stack {
  gap: 0.25rem;
}

/* Album: 2×2 grid (WhatsApp), the fourth tile carries "+N". */
.rotta-album {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 3px;
  width: 330px;
  max-width: 100%;
  overflow: hidden;
  border-radius: 10px;
}

.rotta-album__tile {
  position: relative;
  display: block;
  aspect-ratio: 1;
  padding: 0;
  overflow: hidden;
  background: rgb(var(--slate-4));
  border: 0;
  cursor: zoom-in;
}

.rotta-album--3 .rotta-album__tile:first-child {
  grid-column: span 2;
  aspect-ratio: 2 / 1;
}

.rotta-album__tile img {
  display: block;
  width: 100%;
  height: 100%;
  object-fit: cover;
  transition: opacity 150ms var(--mac-ease, ease);
}

.rotta-album__tile:hover img {
  opacity: 0.92;
}

.rotta-album__tile:focus-visible {
  outline: 2px solid var(--mac-focus);
  outline-offset: -2px;
}

.rotta-album__more {
  position: absolute;
  inset: 0;
  display: grid;
  place-items: center;
  color: #fff;
  font-size: 1.75rem;
  font-weight: 500;
  background: rgb(0 0 0 / 0.45);
}

@media (prefers-reduced-motion: reduce) {
  .rotta-album__tile img {
    transition: none;
  }
}
</style>
