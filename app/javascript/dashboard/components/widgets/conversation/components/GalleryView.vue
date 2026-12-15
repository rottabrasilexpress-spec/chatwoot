<script setup>
import { ref, computed, onMounted, useTemplateRef, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useAlert } from 'dashboard/composables';

import { useStoreGetters } from 'dashboard/composables/store';
import { useKeyboardEvents } from 'dashboard/composables/useKeyboardEvents';
import { useImageZoom } from 'dashboard/composables/useImageZoom';
import { messageTimestamp } from 'shared/helpers/timeHelper';
import { downloadFile } from '@chatwoot/utils';
import { sameOriginStorageUrl } from 'dashboard/helper/URLHelper';

import Avatar from 'next/avatar/Avatar.vue';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';

const props = defineProps({
  attachment: {
    type: Object,
    required: true,
  },
  allAttachments: {
    type: Array,
    required: true,
  },
  autoPlay: {
    type: Boolean,
    default: false,
  },
  // Text for the header in place of the message caption (e.g. a profile photo).
  caption: {
    type: String,
    default: '',
  },
});

const emit = defineEmits(['close']);
const show = defineModel('show', { type: Boolean, default: false });

const { t } = useI18n();
const getters = useStoreGetters();

const ALLOWED_FILE_TYPES = {
  IMAGE: 'image',
  VIDEO: 'video',
  IG_REEL: 'ig_reel',
  AUDIO: 'audio',
};

const isDownloading = ref(false);
const activeAttachment = ref({});
const activeFileType = ref('');

// Open on the attachment that was clicked: albums hold several attachments
// of one message, so match the attachment id before the message id.
const findStartIndex = () => {
  const { id, message_id: messageId } = props.attachment || {};
  let index = id
    ? props.allAttachments.findIndex(attachment => attachment.id === id)
    : -1;
  if (index < 0) {
    index = props.allAttachments.findIndex(
      attachment => attachment.message_id === messageId
    );
  }
  return Math.max(0, index);
};
const activeImageIndex = ref(findStartIndex());

const imageRef = useTemplateRef('imageRef');

const {
  imageWrapperStyle,
  imageStyle,
  onRotate,
  activeImageRotation,
  onZoom,
  onDoubleClickZoomImage,
  onWheelImageZoom,
  onMouseMove,
  onMouseLeave,
  resetZoomAndRotation,
} = useImageZoom(imageRef);

const currentUser = computed(() => getters.getCurrentUser.value);
const hasMoreThanOneAttachment = computed(
  () => props.allAttachments.length > 1
);
const hasPrevious = computed(() => activeImageIndex.value > 0);
const hasNext = computed(
  () => activeImageIndex.value < props.allAttachments.length - 1
);

const readableTime = computed(() => {
  const { created_at: createdAt } = activeAttachment.value;
  if (!createdAt) return '';
  return messageTimestamp(createdAt, 'dd/MM/yyyy, HH:mm') || '';
});

const isImage = computed(
  () => activeFileType.value === ALLOWED_FILE_TYPES.IMAGE
);
const isVideo = computed(() =>
  [ALLOWED_FILE_TYPES.VIDEO, ALLOWED_FILE_TYPES.IG_REEL].includes(
    activeFileType.value
  )
);
const isAudio = computed(
  () => activeFileType.value === ALLOWED_FILE_TYPES.AUDIO
);

const senderDetails = computed(() => {
  const {
    name,
    available_name: availableName,
    avatar_url,
    thumbnail,
    id,
  } = activeAttachment.value?.sender || props.attachment?.sender || {};

  return {
    name:
      currentUser.value?.id === id
        ? t('ROTTA_MESSAGE.GALLERY.YOU')
        : name || availableName || '',
    avatar: thumbnail || avatar_url || '',
  };
});

const fileNameFromDataUrl = computed(() => {
  const { data_url: dataUrl } = activeAttachment.value;
  if (!dataUrl) return '';

  const fileName = dataUrl.split('/').pop()?.split('?')[0];
  try {
    return fileName ? decodeURIComponent(fileName) : '';
  } catch {
    return fileName || '';
  }
});

// The photo's caption is the text of its message, when it is loaded.
const caption = computed(() => {
  if (props.caption) return props.caption;
  const messageId = activeAttachment.value?.message_id;
  if (!messageId) return '';
  const messages = getters.getSelectedChat?.value?.messages || [];
  const message = messages.find(item => item.id === messageId);
  return (message?.content || '').trim();
});

const originalUrl = computed(() =>
  activeAttachment.value?.data_url
    ? sameOriginStorageUrl(activeAttachment.value.data_url)
    : ''
);

const onClose = () => emit('close');

const setImageAndVideoSrc = attachment => {
  const { file_type: type } = attachment;
  if (!Object.values(ALLOWED_FILE_TYPES).includes(type)) return;

  activeAttachment.value = attachment;
  activeFileType.value = type;
};

const onClickChangeAttachment = (attachment, index) => {
  if (!attachment) return;

  activeImageIndex.value = index;
  setImageAndVideoSrc(attachment);
  resetZoomAndRotation();
};

const goPrevious = () =>
  onClickChangeAttachment(
    props.allAttachments[activeImageIndex.value - 1],
    activeImageIndex.value - 1
  );
const goNext = () =>
  onClickChangeAttachment(
    props.allAttachments[activeImageIndex.value + 1],
    activeImageIndex.value + 1
  );

const onClickDownload = async () => {
  const { file_type: type, data_url: url, extension } = activeAttachment.value;
  if (!Object.values(ALLOWED_FILE_TYPES).includes(type)) return;

  try {
    isDownloading.value = true;
    await downloadFile({ url: sameOriginStorageUrl(url), type, extension });
  } catch (error) {
    useAlert(t('GALLERY_VIEW.ERROR_DOWNLOADING'));
  } finally {
    isDownloading.value = false;
  }
};

const keyboardEvents = {
  Escape: { action: onClose },
  ArrowLeft: { action: goPrevious },
  ArrowRight: { action: goNext },
};

useKeyboardEvents(keyboardEvents);

// A sharper copy of the open photo can arrive after the viewer opened (the
// contact's full-size profile photo): show it in place, keeping zoom.
watch(
  () => props.allAttachments[activeImageIndex.value],
  next => {
    const current = activeAttachment.value;
    if (next && next.id === current?.id && next.data_url !== current.data_url) {
      setImageAndVideoSrc(next);
    }
  }
);

onMounted(() => {
  setImageAndVideoSrc(
    props.allAttachments[activeImageIndex.value]?.id === props.attachment?.id
      ? props.allAttachments[activeImageIndex.value]
      : props.attachment
  );
});
</script>

<template>
  <TeleportWithDirection to="body">
    <woot-modal
      v-model:show="show"
      full-width
      :show-close-button="false"
      :on-close="onClose"
    >
      <div class="rotta-lightbox" @click="onClose">
        <header class="rotta-lightbox__header" @click.stop>
          <div class="rotta-lightbox__who">
            <Avatar
              v-if="senderDetails.name || senderDetails.avatar"
              :name="senderDetails.name"
              :src="senderDetails.avatar"
              :size="36"
              rounded-full
              class="flex-shrink-0"
            />
            <div class="flex flex-col min-w-0">
              <span class="rotta-lightbox__name">{{ senderDetails.name }}</span>
              <span class="rotta-lightbox__time">{{ readableTime }}</span>
            </div>
          </div>

          <p
            class="rotta-lightbox__caption"
            :title="caption || fileNameFromDataUrl"
          >
            {{ caption || fileNameFromDataUrl }}
          </p>

          <div class="rotta-lightbox__tools">
            <template v-if="isImage">
              <button
                type="button"
                class="rotta-lightbox__btn"
                :title="t('ROTTA_MESSAGE.GALLERY.ZOOM_IN')"
                :aria-label="t('ROTTA_MESSAGE.GALLERY.ZOOM_IN')"
                @click="onZoom(0.2)"
              >
                <span class="i-lucide-zoom-in size-5" />
              </button>
              <button
                type="button"
                class="rotta-lightbox__btn"
                :title="t('ROTTA_MESSAGE.GALLERY.ZOOM_OUT')"
                :aria-label="t('ROTTA_MESSAGE.GALLERY.ZOOM_OUT')"
                @click="onZoom(-0.2)"
              >
                <span class="i-lucide-zoom-out size-5" />
              </button>
              <button
                type="button"
                class="rotta-lightbox__btn"
                :title="t('ROTTA_MESSAGE.GALLERY.ROTATE')"
                :aria-label="t('ROTTA_MESSAGE.GALLERY.ROTATE')"
                @click="onRotate('clockwise')"
              >
                <span class="i-lucide-rotate-cw size-5" />
              </button>
            </template>
            <a
              v-if="originalUrl"
              :href="originalUrl"
              target="_blank"
              rel="noreferrer noopener nofollow"
              class="rotta-lightbox__btn"
              :title="t('ROTTA_MESSAGE.GALLERY.OPEN_ORIGINAL')"
              :aria-label="t('ROTTA_MESSAGE.GALLERY.OPEN_ORIGINAL')"
            >
              <span class="i-lucide-external-link size-5" />
            </a>
            <button
              type="button"
              class="rotta-lightbox__btn"
              :title="t('ROTTA_MESSAGE.GALLERY.DOWNLOAD')"
              :aria-label="t('ROTTA_MESSAGE.GALLERY.DOWNLOAD')"
              :disabled="isDownloading"
              @click="onClickDownload"
            >
              <span
                :class="
                  isDownloading
                    ? 'i-lucide-loader-circle animate-spin'
                    : 'i-lucide-arrow-down-to-line'
                "
                class="size-5"
              />
            </button>
            <button
              type="button"
              class="rotta-lightbox__btn"
              :title="t('ROTTA_MESSAGE.GALLERY.CLOSE')"
              :aria-label="t('ROTTA_MESSAGE.GALLERY.CLOSE')"
              @click="onClose"
            >
              <span class="i-lucide-x size-5" />
            </button>
          </div>
        </header>

        <main class="rotta-lightbox__stage">
          <div class="rotta-lightbox__side">
            <button
              v-if="hasMoreThanOneAttachment"
              type="button"
              class="rotta-lightbox__nav"
              :disabled="!hasPrevious"
              :aria-label="t('ROTTA_MESSAGE.GALLERY.PREVIOUS')"
              @click.stop="goPrevious"
            >
              <span
                class="ltr:i-lucide-chevron-left rtl:i-lucide-chevron-right size-6"
              />
            </button>
          </div>

          <div class="flex-1 flex items-center justify-center overflow-hidden">
            <div
              v-if="isImage"
              :style="imageWrapperStyle"
              class="flex items-center justify-center origin-center"
              :class="{
                // Adjust dimensions when rotated 90/270 degrees to maintain visibility
                // and prevent image from overflowing container in different aspect ratios
                'w-[calc(100dvh-8rem)] h-[calc(100dvw-7rem)]':
                  activeImageRotation % 180 !== 0,
                'size-full': activeImageRotation % 180 === 0,
              }"
            >
              <img
                ref="imageRef"
                :key="activeAttachment.id || activeAttachment.message_id"
                :src="activeAttachment.data_url"
                :style="imageStyle"
                :alt="caption || fileNameFromDataUrl"
                class="max-h-full max-w-full object-contain duration-150 ease-out transform select-none"
                @click.stop="onDoubleClickZoomImage"
                @wheel.prevent.stop="onWheelImageZoom"
                @mousemove="onMouseMove"
                @mouseleave="onMouseLeave"
              />
            </div>

            <video
              v-if="isVideo"
              :key="activeAttachment.id || activeAttachment.message_id"
              :src="activeAttachment.data_url"
              controls
              playsInline
              :autoplay="autoPlay"
              class="max-h-full max-w-full object-contain"
              @click.stop
            />

            <audio
              v-if="isAudio"
              :key="activeAttachment.id || activeAttachment.message_id"
              controls
              :autoplay="autoPlay"
              class="w-full max-w-md"
              @click.stop
            >
              <source :src="`${activeAttachment.data_url}?t=${Date.now()}`" />
            </audio>
          </div>

          <div class="rotta-lightbox__side">
            <button
              v-if="hasMoreThanOneAttachment"
              type="button"
              class="rotta-lightbox__nav"
              :disabled="!hasNext"
              :aria-label="t('ROTTA_MESSAGE.GALLERY.NEXT')"
              @click.stop="goNext"
            >
              <span
                class="ltr:i-lucide-chevron-right rtl:i-lucide-chevron-left size-6"
              />
            </button>
          </div>
        </main>

        <footer v-if="hasMoreThanOneAttachment" class="rotta-lightbox__footer">
          <span class="rotta-lightbox__counter">
            {{
              t('ROTTA_MESSAGE.GALLERY.POSITION', {
                current: activeImageIndex + 1,
                total: allAttachments.length,
              })
            }}
          </span>
        </footer>
      </div>
    </woot-modal>
  </TeleportWithDirection>
</template>

<style scoped>
/* WhatsApp-style media viewer: a dark scrim, the photo centred, sender and
   caption on top. Colours are fixed (not theme tokens): the scrim is dark in
   both themes. */
.rotta-lightbox {
  display: flex;
  flex-direction: column;
  width: inherit;
  height: inherit;
  overflow: hidden;
  color: #ececec;
  background: rgb(12 12 12 / 0.96);
  user-select: none;
  animation: rotta-lightbox-in 150ms var(--mac-ease, ease-out);
}

.rotta-lightbox__header {
  z-index: 10;
  display: flex;
  align-items: center;
  gap: 1rem;
  min-height: 3.75rem;
  padding: 0.5rem 1rem;
}

.rotta-lightbox__who {
  display: flex;
  flex: 0 1 16rem;
  min-width: 0;
  align-items: center;
  gap: 0.625rem;
}

.rotta-lightbox__name {
  overflow: hidden;
  font-size: 0.9375rem;
  font-weight: 600;
  white-space: nowrap;
  text-overflow: ellipsis;
}

.rotta-lightbox__time {
  color: rgb(255 255 255 / 0.6);
  font-size: 0.75rem;
  font-variant-numeric: tabular-nums;
}

.rotta-lightbox__caption {
  display: -webkit-box;
  flex: 1 1 auto;
  min-width: 0;
  margin: 0;
  overflow: hidden;
  color: rgb(255 255 255 / 0.85);
  font-size: 0.875rem;
  text-align: center;
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
}

.rotta-lightbox__tools {
  display: flex;
  flex: 0 0 auto;
  align-items: center;
  gap: 0.25rem;
}

.rotta-lightbox__btn,
.rotta-lightbox__nav {
  display: grid;
  place-items: center;
  color: rgb(255 255 255 / 0.85);
  background: transparent;
  border: 0;
  border-radius: 999px;
  transition:
    background-color 150ms var(--mac-ease, ease),
    color 150ms var(--mac-ease, ease);
}

.rotta-lightbox__btn {
  width: 2.5rem;
  height: 2.5rem;
}

.rotta-lightbox__nav {
  width: 3rem;
  height: 3rem;
  background: rgb(255 255 255 / 0.08);
}

.rotta-lightbox__btn:hover,
.rotta-lightbox__nav:hover:not(:disabled) {
  color: #fff;
  background: rgb(255 255 255 / 0.14);
}

.rotta-lightbox__nav:disabled {
  opacity: 0.3;
  cursor: default;
}

.rotta-lightbox__btn:focus-visible,
.rotta-lightbox__nav:focus-visible {
  outline: 2px solid rgb(255 255 255 / 0.7);
  outline-offset: 2px;
}

.rotta-lightbox__stage {
  display: flex;
  flex: 1 1 auto;
  min-height: 0;
  align-items: stretch;
  overflow: hidden;
}

.rotta-lightbox__side {
  display: flex;
  flex: 0 0 4.5rem;
  align-items: center;
  justify-content: center;
}

.rotta-lightbox__footer {
  display: flex;
  height: 3rem;
  align-items: center;
  justify-content: center;
}

.rotta-lightbox__counter {
  padding: 0.25rem 0.75rem;
  color: rgb(255 255 255 / 0.8);
  font-size: 0.8125rem;
  font-variant-numeric: tabular-nums;
  background: rgb(255 255 255 / 0.08);
  border-radius: 999px;
}

@media (max-width: 767px) {
  .rotta-lightbox__header {
    flex-wrap: wrap;
    gap: 0.5rem;
    padding: 0.5rem;
  }

  .rotta-lightbox__caption {
    order: 3;
    flex-basis: 100%;
    text-align: start;
  }

  .rotta-lightbox__side {
    flex-basis: 3rem;
  }
}

@keyframes rotta-lightbox-in {
  from {
    opacity: 0;
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-lightbox {
    animation: none;
  }

  .rotta-lightbox__btn,
  .rotta-lightbox__nav {
    transition: none;
  }
}
</style>
