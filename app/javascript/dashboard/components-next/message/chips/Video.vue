<script setup>
import { computed, ref } from 'vue';
import { useI18n } from 'vue-i18n';
import { useSnakeCase } from 'dashboard/composables/useTransformKeys';
import { useMessageContext } from '../provider.js';
import GalleryView from 'dashboard/components/widgets/conversation/components/GalleryView.vue';

// WhatsApp video: the first frame as poster, a play button, the length in
// the corner; it plays in the media viewer.
const props = defineProps({
  attachment: {
    type: Object,
    required: true,
  },
  isReel: { type: Boolean, default: false },
});

const emit = defineEmits(['error']);

const { t } = useI18n();
const showGallery = ref(false);
const hasError = ref(false);
const duration = ref(0);
const ratio = ref(0);

const { filteredCurrentChatAttachments } = useMessageContext();

// "#t=0.1" makes browsers paint the first frame without playing.
const posterSrc = computed(() => {
  const url = props.attachment.dataUrl || '';
  return url && !url.includes('#') ? `${url}#t=0.1` : url;
});

const frameStyle = computed(() => {
  const value = Math.min(2.4, Math.max(0.55, ratio.value || 16 / 9));
  const width = props.isReel ? 200 : Math.round(Math.min(330, 330 * value));
  return { width: `${width}px`, maxWidth: '100%', aspectRatio: `${value}` };
});

const durationLabel = computed(() => {
  const total = Math.round(duration.value);
  if (!Number.isFinite(total) || total <= 0) return '';
  const minutes = Math.floor(total / 60);
  return `${minutes}:${String(total % 60).padStart(2, '0')}`;
});

const onMetadata = event => {
  const video = event.target;
  if (Number.isFinite(video.duration)) duration.value = video.duration;
  if (video.videoWidth && video.videoHeight) {
    ratio.value = video.videoWidth / video.videoHeight;
  }
};

const onError = () => {
  hasError.value = true;
  emit('error');
};

const open = () => {
  if (!hasError.value) showGallery.value = true;
};
</script>

<template>
  <div
    class="rotta-video skip-context-menu"
    :style="frameStyle"
    role="button"
    tabindex="0"
    :aria-label="t('ROTTA_MESSAGE.PLAY_VIDEO')"
    @click.stop="open"
    @keydown.enter.prevent="open"
    @keydown.space.prevent="open"
  >
    <div v-if="hasError" class="rotta-video__error">
      <span class="i-lucide-video-off size-5" aria-hidden="true" />
      <span>{{ t('ROTTA_MESSAGE.VIDEO_UNAVAILABLE') }}</span>
    </div>
    <template v-else>
      <video
        :src="posterSrc"
        class="rotta-video__poster skip-context-menu"
        muted
        playsinline
        preload="metadata"
        tabindex="-1"
        @loadedmetadata="onMetadata"
        @error="onError"
      />
      <span class="rotta-video__play" aria-hidden="true">
        <span class="i-ri-play-fill size-7" />
      </span>
      <span v-if="durationLabel" class="rotta-video__duration">
        <span class="i-lucide-video size-3" aria-hidden="true" />
        {{ durationLabel }}
      </span>
      <span v-if="isReel" class="rotta-video__reel" aria-hidden="true">
        <span class="i-lucide-instagram size-4" />
      </span>
    </template>
  </div>
  <GalleryView
    v-if="showGallery"
    v-model:show="showGallery"
    :attachment="useSnakeCase(attachment)"
    :all-attachments="filteredCurrentChatAttachments"
    auto-play
    @close="() => (showGallery = false)"
  />
</template>

<style scoped>
.rotta-video {
  position: relative;
  max-width: 100%;
  max-height: 330px;
  overflow: hidden;
  background: rgb(20 20 20);
  border-radius: 10px;
  cursor: pointer;
}

.rotta-video:focus-visible {
  outline: 2px solid var(--mac-focus);
  outline-offset: 2px;
}

.rotta-video__poster {
  display: block;
  width: 100%;
  height: 100%;
  object-fit: cover;
  pointer-events: none;
}

.rotta-video__play {
  position: absolute;
  top: 50%;
  left: 50%;
  display: grid;
  width: 3.25rem;
  height: 3.25rem;
  place-items: center;
  color: #fff;
  background: rgb(0 0 0 / 0.45);
  border-radius: 999px;
  transform: translate(-50%, -50%);
  transition: background-color 150ms var(--mac-ease, ease);
}

.rotta-video:hover .rotta-video__play {
  background: rgb(0 0 0 / 0.6);
}

.rotta-video__duration {
  position: absolute;
  bottom: 0.375rem;
  inset-inline-start: 0.5rem;
  display: inline-flex;
  align-items: center;
  gap: 0.25rem;
  padding: 0.0625rem 0.375rem;
  color: #fff;
  font-size: 11px;
  font-variant-numeric: tabular-nums;
  background: rgb(0 0 0 / 0.4);
  border-radius: 999px;
}

.rotta-video__reel {
  position: absolute;
  top: 0.5rem;
  inset-inline-end: 0.5rem;
  color: #fff;
}

.rotta-video__error {
  display: flex;
  height: 100%;
  min-height: 6rem;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 0.375rem;
  color: rgb(var(--slate-11));
  font-size: 0.75rem;
  background: rgb(var(--slate-3));
}

@media (prefers-reduced-motion: reduce) {
  .rotta-video__play {
    transition: none;
  }
}
</style>
