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
// Quick Look window: the green light toggles between a centred window and
// one that fills the screen.
const isMaximized = ref(false);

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
        <div
          class="rotta-lightbox__window"
          :class="{ 'is-max': isMaximized }"
          @click.stop
        >
          <header class="rotta-lightbox__header">
            <div class="rotta-lightbox__lights">
              <button
                type="button"
                class="rotta-lightbox__light is-close"
                :title="t('ROTTA_MESSAGE.GALLERY.CLOSE')"
                :aria-label="t('ROTTA_MESSAGE.GALLERY.CLOSE')"
                @click="onClose"
              >
                <span class="i-lucide-x" aria-hidden="true" />
              </button>
              <button
                type="button"
                class="rotta-lightbox__light is-zoom"
                :title="
                  isMaximized
                    ? t('ROTTA_MESSAGE.GALLERY.RESTORE')
                    : t('ROTTA_MESSAGE.GALLERY.MAXIMIZE')
                "
                :aria-label="
                  isMaximized
                    ? t('ROTTA_MESSAGE.GALLERY.RESTORE')
                    : t('ROTTA_MESSAGE.GALLERY.MAXIMIZE')
                "
                :aria-pressed="isMaximized"
                @click="isMaximized = !isMaximized"
              >
                <span
                  :class="
                    isMaximized ? 'i-lucide-minimize-2' : 'i-lucide-maximize-2'
                  "
                  aria-hidden="true"
                />
              </button>
            </div>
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
                <span class="rotta-lightbox__name">{{
                  senderDetails.name
                }}</span>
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
                  <span class="i-lucide-zoom-in size-[1.0625rem]" />
                </button>
                <button
                  type="button"
                  class="rotta-lightbox__btn"
                  :title="t('ROTTA_MESSAGE.GALLERY.ZOOM_OUT')"
                  :aria-label="t('ROTTA_MESSAGE.GALLERY.ZOOM_OUT')"
                  @click="onZoom(-0.2)"
                >
                  <span class="i-lucide-zoom-out size-[1.0625rem]" />
                </button>
                <button
                  type="button"
                  class="rotta-lightbox__btn"
                  :title="t('ROTTA_MESSAGE.GALLERY.ROTATE')"
                  :aria-label="t('ROTTA_MESSAGE.GALLERY.ROTATE')"
                  @click="onRotate('clockwise')"
                >
                  <span class="i-lucide-rotate-cw size-[1.0625rem]" />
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
                <span class="i-lucide-external-link size-[1.0625rem]" />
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
                  class="size-[1.0625rem]"
                />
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

            <div
              class="flex-1 flex items-center justify-center overflow-hidden"
            >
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

          <footer
            v-if="hasMoreThanOneAttachment"
            class="rotta-lightbox__footer"
          >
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
      </div>
    </woot-modal>
  </TeleportWithDirection>
</template>

<style scoped>
/* macOS Quick Look: the app stays visible behind a frosted veil and the
   media floats in a window with its own title bar. Light and dark follow
   the app theme; the photo area is always neutral so colours stay true. */
.rotta-lightbox {
  display: flex;
  width: inherit;
  height: inherit;
  align-items: center;
  justify-content: center;
  padding: clamp(0.75rem, 3vw, 2.5rem);
  overflow: hidden;
  background: rgb(236 233 227 / 0.42);
  backdrop-filter: blur(22px) saturate(1.2);
  -webkit-backdrop-filter: blur(22px) saturate(1.2);
  user-select: none;
  animation: rotta-lightbox-veil 180ms cubic-bezier(0.23, 1, 0.32, 1);
}

.dark .rotta-lightbox {
  background: rgb(18 18 17 / 0.5);
}

.rotta-lightbox__window {
  --ql-bg: rgb(251 250 248 / 0.94);
  --ql-bar: rgb(255 255 255 / 0.72);
  --ql-ink: #1d1d1f;
  --ql-ink-soft: rgb(29 29 31 / 0.6);
  --ql-hover: rgb(0 0 0 / 0.06);
  --ql-stage: rgb(0 0 0 / 0.035);

  display: flex;
  width: min(72rem, 100%);
  height: min(48rem, 100%);
  flex-direction: column;
  overflow: hidden;
  color: var(--ql-ink);
  background: var(--ql-bg);
  border-radius: 1rem;
  box-shadow:
    0 0 0 0.5px rgb(0 0 0 / 0.14),
    inset 0 0.5px 0 rgb(255 255 255 / 0.7),
    0 24px 70px rgb(0 0 0 / 0.28),
    0 8px 20px rgb(0 0 0 / 0.12);
  animation: rotta-lightbox-in 240ms cubic-bezier(0.23, 1, 0.32, 1);
  transition:
    width 260ms cubic-bezier(0.32, 0.72, 0, 1),
    height 260ms cubic-bezier(0.32, 0.72, 0, 1),
    border-radius 260ms cubic-bezier(0.32, 0.72, 0, 1);
}

.dark .rotta-lightbox__window {
  --ql-bg: rgb(40 39 37 / 0.94);
  --ql-bar: rgb(52 51 48 / 0.8);
  --ql-ink: #f0efed;
  --ql-ink-soft: rgb(240 239 237 / 0.6);
  --ql-hover: rgb(255 255 255 / 0.08);
  --ql-stage: rgb(0 0 0 / 0.22);

  box-shadow:
    0 0 0 0.5px rgb(255 255 255 / 0.1),
    inset 0 0.5px 0 rgb(255 255 255 / 0.08),
    0 24px 70px rgb(0 0 0 / 0.55);
}

.rotta-lightbox__window.is-max {
  width: 100%;
  height: 100%;
  border-radius: 0.75rem;
}

.rotta-lightbox__header {
  z-index: 10;
  display: flex;
  align-items: center;
  gap: 0.875rem;
  min-height: 3.25rem;
  padding: 0.5rem 0.75rem 0.5rem 0.875rem;
  background: var(--ql-bar);
  border-bottom: 0.5px solid rgb(0 0 0 / 0.08);
  backdrop-filter: blur(20px);
}

.dark .rotta-lightbox__header {
  border-bottom-color: rgb(255 255 255 / 0.06);
}

/* Traffic lights: red closes, green zooms the window. The glyphs stay
   visible so it is always clear which does what. */
.rotta-lightbox__lights {
  display: flex;
  flex: 0 0 auto;
  align-items: center;
  gap: 0.5rem;
}

.rotta-lightbox__light {
  display: grid;
  width: 0.875rem;
  height: 0.875rem;
  place-items: center;
  padding: 0;
  color: rgb(0 0 0 / 0.55);
  border: 0;
  border-radius: 999px;
  box-shadow: inset 0 0 0 0.5px rgb(0 0 0 / 0.18);
  transition: filter 120ms ease;
}

.rotta-lightbox__light span {
  width: 0.5625rem;
  height: 0.5625rem;
}

.rotta-lightbox__light.is-close {
  background: #ff5f57;
}

.rotta-lightbox__light.is-zoom {
  background: #28c840;
}

.rotta-lightbox__light:hover {
  filter: brightness(0.92);
}

.rotta-lightbox__light:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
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
  color: var(--ql-ink-soft);
  font-size: 0.75rem;
  font-variant-numeric: tabular-nums;
}

.rotta-lightbox__caption {
  display: -webkit-box;
  flex: 1 1 auto;
  min-width: 0;
  margin: 0;
  overflow: hidden;
  color: var(--ql-ink-soft);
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
  color: var(--ql-ink);
  background: transparent;
  border: 0;
  border-radius: 0.5rem;
  transition:
    background-color 150ms var(--mac-ease, ease),
    color 150ms var(--mac-ease, ease);
}

.rotta-lightbox__btn {
  width: 2rem;
  height: 2rem;
  opacity: 0.8;
}

.rotta-lightbox__nav {
  width: 2.5rem;
  height: 2.5rem;
  border-radius: 999px;
  background: var(--ql-bar);
  box-shadow:
    0 0 0 0.5px rgb(0 0 0 / 0.1),
    0 2px 8px rgb(0 0 0 / 0.12);
}

.rotta-lightbox__btn:hover,
.rotta-lightbox__nav:hover:not(:disabled) {
  opacity: 1;
  background: var(--ql-hover);
}

.rotta-lightbox__nav:disabled {
  opacity: 0.3;
  cursor: default;
}

.rotta-lightbox__btn:focus-visible,
.rotta-lightbox__nav:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

.rotta-lightbox__stage {
  display: flex;
  flex: 1 1 auto;
  min-height: 0;
  align-items: stretch;
  overflow: hidden;
  padding: 0.75rem 0;
  background: var(--ql-stage);
}

.rotta-lightbox__side {
  display: flex;
  flex: 0 0 4.5rem;
  align-items: center;
  justify-content: center;
}

.rotta-lightbox__footer {
  display: flex;
  height: 2.75rem;
  background: var(--ql-bar);
  border-top: 0.5px solid rgb(0 0 0 / 0.06);
  align-items: center;
  justify-content: center;
}

.rotta-lightbox__counter {
  padding: 0.25rem 0.75rem;
  color: var(--ql-ink-soft);
  font-size: 0.8125rem;
  font-variant-numeric: tabular-nums;
  background: var(--ql-hover);
  border-radius: 999px;
}

@media (max-width: 767px) {
  .rotta-lightbox {
    padding: 0;
  }

  .rotta-lightbox__window {
    width: 100%;
    height: 100%;
    border-radius: 0;
  }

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

@keyframes rotta-lightbox-veil {
  from {
    opacity: 0;
  }
}

@keyframes rotta-lightbox-in {
  from {
    opacity: 0;
    transform: scale(0.96);
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-lightbox,
  .rotta-lightbox__window {
    animation: none;
    transition: none;
  }

  .rotta-lightbox__btn,
  .rotta-lightbox__nav {
    transition: none;
  }
}
</style>
