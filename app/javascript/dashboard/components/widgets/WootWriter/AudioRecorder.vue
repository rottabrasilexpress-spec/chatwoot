<script setup>
import getUuid from 'widget/helpers/uuid';
import { ref, computed, onMounted, onUnmounted } from 'vue';
import { useI18n } from 'vue-i18n';
import WaveSurfer from 'wavesurfer.js';
import RecordPlugin from 'wavesurfer.js/dist/plugins/record.js';
import { convertAudio } from './utils/audioConversionUtils';

const props = defineProps({
  audioRecordFormat: {
    type: String,
    required: true,
  },
  // The composer is still stopping/converting/uploading this audio.
  isBusy: {
    type: Boolean,
    default: false,
  },
});

const emit = defineEmits([
  'recorderProgressChanged',
  'finishRecord',
  'pause',
  'play',
  'recordError',
  'send',
  'discard',
]);

const { t } = useI18n();

// WhatsApp-style voice note bar.
// status: starting → recording ⇄ paused → sending → stopped
const STATUS = {
  STARTING: 'starting',
  RECORDING: 'recording',
  PAUSED: 'paused',
  SENDING: 'sending',
  STOPPED: 'stopped',
};

const rootRef = ref(null);
const waveformContainer = ref(null);
const previewContainer = ref(null);
const wavesurfer = ref(null);
const record = ref(null);
const status = ref(STATUS.STARTING);
const durationMs = ref(0);
const isPreviewPlaying = ref(false);
const previewTimeMs = ref(0);

let preview = null;
let lastAudioBlob = null;
let lastRecordedFile = null;
let previewUrl = null;
let pendingRecordingEnd = null;
let hasFinished = false;
let isDiscarded = false;
let isUnmounted = false;

const isRecording = computed(() => status.value === STATUS.RECORDING);
const isPaused = computed(() => status.value === STATUS.PAUSED);
const isSending = computed(() => status.value === STATUS.SENDING);
const showsLiveBar = computed(
  () => status.value === STATUS.STARTING || status.value === STATUS.RECORDING
);
const showsPreview = computed(
  () => status.value === STATUS.PAUSED || status.value === STATUS.STOPPED
);
const isActive = () =>
  status.value === STATUS.RECORDING || status.value === STATUS.PAUSED;

// WhatsApp clock: 0:07, 1:23, 12:05.
const formatClock = ms => {
  const totalSeconds = Math.max(0, Math.floor((ms || 0) / 1000));
  const minutes = Math.floor(totalSeconds / 60);
  const seconds = String(totalSeconds % 60).padStart(2, '0');
  return `${minutes}:${seconds}`;
};

const timerText = computed(() =>
  formatClock(
    isPreviewPlaying.value || previewTimeMs.value >= 50
      ? previewTimeMs.value
      : durationMs.value
  )
);
const liveTimerText = computed(() => formatClock(durationMs.value));

const AUDIO_EXTENSION_MAP = {
  'audio/ogg': 'ogg',
  'audio/mp3': 'mp3',
  'audio/mpeg': 'mp3',
  'audio/wav': 'wav',
  'audio/webm': 'webm',
};

const getRecordPluginOptions = audioFormat => {
  const options = {
    scrollingWaveform: true,
    scrollingWaveformWindow: 4,
    renderRecordedAudio: false,
  };
  if (
    audioFormat === 'audio/ogg' &&
    MediaRecorder.isTypeSupported('audio/ogg;codecs=opus')
  ) {
    options.mimeType = 'audio/ogg;codecs=opus';
  }
  return options;
};

// Canvas can't resolve CSS variables, so read the theme triplets once.
const themeColor = (name, fallback) => {
  const el = rootRef.value || document.documentElement;
  const value = getComputedStyle(el).getPropertyValue(name).trim();
  return value ? `rgb(${value})` : fallback;
};

const WAVE_BARS = { barWidth: 2, barGap: 2, barRadius: 2 };

const destroyPreview = () => {
  if (preview) {
    preview.destroy();
    preview = null;
  }
  if (previewUrl) {
    URL.revokeObjectURL(previewUrl);
    previewUrl = null;
  }
  isPreviewPlaying.value = false;
  previewTimeMs.value = 0;
};

const buildPreview = blob => {
  destroyPreview();
  if (!blob || !blob.size || !previewContainer.value) return;
  previewUrl = URL.createObjectURL(blob);
  preview = WaveSurfer.create({
    container: previewContainer.value,
    url: previewUrl,
    height: 28,
    ...WAVE_BARS,
    waveColor: themeColor('--slate-9', '#8f8f8f'),
    progressColor: themeColor('--blue-9', '#b0623a'),
    cursorWidth: 0,
    dragToSeek: true,
    normalize: true,
    // MediaRecorder webm has no duration header; decoding into a Web Audio
    // buffer gives the real length for progress, seeking and playback.
    backend: 'WebAudio',
  });
  preview.on('play', () => {
    isPreviewPlaying.value = true;
    emit('play');
  });
  preview.on('pause', () => {
    isPreviewPlaying.value = false;
    emit('pause');
  });
  preview.on('finish', () => {
    isPreviewPlaying.value = false;
    previewTimeMs.value = 0;
  });
  preview.on('timeupdate', time => {
    previewTimeMs.value = time * 1000;
  });
};

const releaseMic = () => {
  try {
    record.value?.stopRecording();
  } catch {
    // MediaRecorder may already be inactive.
  }
  record.value?.stopMic();
};

const handleRecordEnd = async blob => {
  if (isDiscarded || hasFinished) return;
  hasFinished = true;
  try {
    const audioBlob = await convertAudio(blob, props.audioRecordFormat);
    // Use the converted blob's actual type, which may differ from the
    // requested format when the browser can't produce it (e.g. Safari falls
    // back to MP3 instead of OGG). This keeps the filename, content type, and
    // voice-note flag consistent with the real bytes.
    const audioType = audioBlob.type || props.audioRecordFormat;
    const ext = AUDIO_EXTENSION_MAP[audioType] || 'mp3';
    const fileName = `${getUuid()}.${ext}`;
    const file = new File([audioBlob], fileName, { type: audioType });
    const recordedFile = {
      name: file.name,
      type: file.type,
      size: file.size,
      file,
    };
    if (isDiscarded) return;
    lastAudioBlob = audioBlob;
    lastRecordedFile = recordedFile;
    // On the send path the bar keeps its spinner until the composer resets.
    if (!pendingRecordingEnd) {
      status.value = STATUS.STOPPED;
      buildPreview(audioBlob);
    }
    emit('finishRecord', recordedFile);
    pendingRecordingEnd?.resolve(recordedFile);
    pendingRecordingEnd = null;
  } catch (error) {
    status.value = STATUS.STOPPED;
    pendingRecordingEnd?.reject(error);
    pendingRecordingEnd = null;
    emit('recordError', { error });
  }
};

const initWaveSurfer = () => {
  wavesurfer.value = WaveSurfer.create({
    container: waveformContainer.value,
    height: 28,
    ...WAVE_BARS,
    waveColor: themeColor('--slate-9', '#8f8f8f'),
    progressColor: themeColor('--slate-9', '#8f8f8f'),
    cursorWidth: 0,
    interact: false,
    plugins: [
      RecordPlugin.create(getRecordPluginOptions(props.audioRecordFormat)),
    ],
  });

  record.value = wavesurfer.value.plugins[0];

  record.value.on('record-end', handleRecordEnd);
  record.value.on('record-pause', blob => {
    if (status.value === STATUS.PAUSED) buildPreview(blob);
  });
  record.value.on('record-progress', time => {
    durationMs.value = time;
    emit('recorderProgressChanged', formatClock(time));
  });
};

function stopRecordingAndGetFile() {
  if (pendingRecordingEnd) return pendingRecordingEnd.promise;
  if (!isActive()) return Promise.resolve(null);

  let resolve;
  let reject;
  const promise = new Promise((resolvePromise, rejectPromise) => {
    resolve = resolvePromise;
    reject = rejectPromise;
  });
  pendingRecordingEnd = { promise, resolve, reject };
  status.value = STATUS.SENDING;
  destroyPreview();
  try {
    // Works from both "recording" and "paused": MediaRecorder.stop() flushes
    // every chunk of the single continuous stream into one record-end blob.
    record.value.stopRecording();
  } catch (error) {
    pendingRecordingEnd.reject(error);
    pendingRecordingEnd = null;
  }
  return promise;
}

const stopRecording = () => {
  stopRecordingAndGetFile().catch(() => {});
};

const startRecording = async () => {
  try {
    await record.value.startRecording();
    if (isUnmounted || isDiscarded) {
      // Permission was granted after the bar closed: free the mic at once.
      record.value.destroy();
      return;
    }
    status.value = STATUS.RECORDING;
  } catch (error) {
    if (isUnmounted || isDiscarded) return;
    status.value = STATUS.STOPPED;
    emit('recordError', { error });
  }
};

const pauseRecording = () => {
  if (!isRecording.value) return;
  status.value = STATUS.PAUSED;
  record.value.pauseRecording();
};

const resumeRecording = () => {
  if (!isPaused.value) return;
  destroyPreview();
  status.value = STATUS.RECORDING;
  record.value.resumeRecording();
};

// The composer could not attach the audio: let the agent listen, retry or
// discard instead of leaving the spinner on screen.
const showSendFailed = () => {
  if (status.value !== STATUS.SENDING || !lastAudioBlob) return;
  status.value = STATUS.STOPPED;
  buildPreview(lastAudioBlob);
};

// Retry after a failed upload: the composer re-uploads this same file.
const getRecordedFile = () => lastRecordedFile;

const markSending = () => {
  if (status.value !== STATUS.STOPPED) return;
  destroyPreview();
  status.value = STATUS.SENDING;
};

const canDiscard = computed(() => !props.isBusy);

const playPause = () => {
  if (!preview) return;
  preview.playPause();
};

const discard = () => {
  // Only while the composer is mid-finalize (stop → convert → upload) is the
  // audio out of our hands; after that a stuck "sending" bar can be thrown away.
  if (!canDiscard.value || pendingRecordingEnd) return;
  isDiscarded = true;
  destroyPreview();
  releaseMic();
  pendingRecordingEnd = null;
  emit('discard');
};

const send = () => {
  if (isSending.value || status.value === STATUS.STARTING) return;
  emit('send');
};

// Enter/Esc belong to the bar only when focus is on the bar itself or on
// nothing (body). Inputs, dialogs, the command bar, lightboxes, etc. keep them.
const isOwnKeyTarget = target => {
  if (!target) return false;
  if (rootRef.value?.contains(target)) return true;
  return target === document.body || target === document.documentElement;
};

const onKeydown = event => {
  if (event.isComposing || event.defaultPrevented) return;
  if (event.key !== 'Escape' && event.key !== 'Enter') return;
  if (!isOwnKeyTarget(event.target)) return;
  if (event.key === 'Escape') {
    if (!canDiscard.value || pendingRecordingEnd) return;
    event.preventDefault();
    event.stopPropagation();
    discard();
    return;
  }
  if (event.shiftKey) return;
  // A focused bar button handles Enter as its own click.
  if (event.target.closest?.('button')) return;
  event.preventDefault();
  event.stopPropagation();
  send();
};

onMounted(() => {
  document.addEventListener('keydown', onKeydown, true);
  initWaveSurfer();
  startRecording();
  // The mic button that opened the bar is gone; keep keyboard focus here so
  // Enter sends and Esc discards.
  rootRef.value?.focus?.({ preventScroll: true });
});

onUnmounted(() => {
  isUnmounted = true;
  document.removeEventListener('keydown', onKeydown, true);
  destroyPreview();
  if (pendingRecordingEnd) {
    pendingRecordingEnd.reject(new Error('Recorder closed'));
    pendingRecordingEnd = null;
  }
  if (!hasFinished) isDiscarded = true;
  releaseMic();
  if (wavesurfer.value) {
    // Also destroys RecordPlugin: stops MediaRecorder + mic tracks and closes
    // the analyser AudioContext.
    wavesurfer.value.destroy();
  }
});

defineExpose({
  playPause,
  stopRecording,
  stopRecordingAndGetFile,
  pauseRecording,
  resumeRecording,
  discard,
  showSendFailed,
  getRecordedFile,
  markSending,
  record,
});
</script>

<template>
  <div
    ref="rootRef"
    class="rotta-voice-bar"
    tabindex="-1"
    role="group"
    :aria-label="t('CONVERSATION.REPLYBOX.VOICE_RECORDER.LABEL')"
    data-test="voice-recorder-bar"
    :data-status="status"
  >
    <button
      v-tooltip.top="t('CONVERSATION.REPLYBOX.VOICE_RECORDER.DISCARD')"
      type="button"
      class="rotta-voice-bar__btn"
      data-test="voice-discard"
      :aria-label="t('CONVERSATION.REPLYBOX.VOICE_RECORDER.DISCARD')"
      :disabled="!canDiscard"
      @click="discard"
    >
      <span class="i-ph-trash size-[18px]" aria-hidden="true" />
    </button>

    <div
      v-if="showsLiveBar"
      class="rotta-voice-bar__clock"
      data-test="voice-live-timer"
    >
      <span class="rotta-voice-bar__dot" aria-hidden="true" />
      <span class="tabular-nums">{{ liveTimerText }}</span>
      <span class="sr-only" aria-live="polite">
        {{ t('CONVERSATION.REPLYBOX.VOICE_RECORDER.RECORDING') }}
      </span>
    </div>

    <button
      v-if="showsPreview"
      v-tooltip.top="
        isPreviewPlaying
          ? t('CONVERSATION.REPLYBOX.VOICE_RECORDER.PAUSE_PREVIEW')
          : t('CONVERSATION.REPLYBOX.VOICE_RECORDER.PLAY_PREVIEW')
      "
      type="button"
      class="rotta-voice-bar__btn"
      data-test="voice-preview-toggle"
      :aria-label="
        isPreviewPlaying
          ? t('CONVERSATION.REPLYBOX.VOICE_RECORDER.PAUSE_PREVIEW')
          : t('CONVERSATION.REPLYBOX.VOICE_RECORDER.PLAY_PREVIEW')
      "
      :aria-pressed="isPreviewPlaying"
      @click="playPause"
    >
      <span
        :class="isPreviewPlaying ? 'i-ph-pause-fill' : 'i-ph-play-fill'"
        class="size-[18px]"
        aria-hidden="true"
      />
    </button>

    <div
      v-show="showsLiveBar"
      ref="waveformContainer"
      class="rotta-voice-bar__wave"
      aria-hidden="true"
    />
    <div
      v-show="showsPreview"
      ref="previewContainer"
      class="rotta-voice-bar__wave rotta-voice-bar__wave--preview"
      data-test="voice-preview-wave"
    />

    <span
      v-if="showsPreview"
      class="rotta-voice-bar__time tabular-nums"
      data-test="voice-preview-timer"
    >
      {{ timerText }}
      <span class="sr-only">
        {{ t('CONVERSATION.REPLYBOX.VOICE_RECORDER.PAUSED') }}
      </span>
    </span>

    <span
      v-if="isSending"
      class="rotta-voice-bar__time"
      role="status"
      data-test="voice-sending"
    >
      <span class="sr-only">
        {{ t('CONVERSATION.REPLYBOX.VOICE_RECORDER.SENDING') }}
      </span>
    </span>

    <button
      v-if="showsLiveBar"
      v-tooltip.top="t('CONVERSATION.REPLYBOX.VOICE_RECORDER.PAUSE_RECORDING')"
      type="button"
      class="rotta-voice-bar__btn"
      data-test="voice-pause"
      :aria-label="t('CONVERSATION.REPLYBOX.VOICE_RECORDER.PAUSE_RECORDING')"
      :disabled="!isRecording"
      @click="pauseRecording"
    >
      <span class="i-ph-pause-fill size-[18px]" aria-hidden="true" />
    </button>
    <button
      v-else-if="isPaused"
      v-tooltip.top="t('CONVERSATION.REPLYBOX.VOICE_RECORDER.RESUME_RECORDING')"
      type="button"
      class="rotta-voice-bar__btn rotta-voice-bar__btn--resume"
      data-test="voice-resume"
      :aria-label="t('CONVERSATION.REPLYBOX.VOICE_RECORDER.RESUME_RECORDING')"
      @click="resumeRecording"
    >
      <span class="i-ph-microphone-fill size-[18px]" aria-hidden="true" />
    </button>

    <button
      v-tooltip.top="t('CONVERSATION.REPLYBOX.VOICE_RECORDER.SEND')"
      type="button"
      class="rotta-voice-bar__send"
      data-test="voice-send"
      :aria-label="t('CONVERSATION.REPLYBOX.VOICE_RECORDER.SEND')"
      :aria-busy="isSending"
      :disabled="isSending || status === 'starting'"
      @click="send"
    >
      <span
        v-if="isSending"
        class="i-ph-circle-notch size-[18px] animate-spin"
        aria-hidden="true"
      />
      <span
        v-else
        class="i-ph-paper-plane-right-fill size-[18px]"
        aria-hidden="true"
      />
    </button>
  </div>
</template>

<style scoped>
.rotta-voice-bar {
  display: flex;
  outline: none;
  align-items: center;
  gap: 6px;
  width: 100%;
  min-height: 44px;
  padding: 4px 6px;
  border-radius: var(--mac-radius-control, 7px);
  background: rgb(var(--solid-2));
  box-shadow: inset 0 0 0 1px var(--mac-hairline, rgba(13, 13, 13, 0.08));
  color: rgb(var(--slate-11));
}

.rotta-voice-bar__btn,
.rotta-voice-bar__send {
  display: inline-grid;
  place-items: center;
  flex-shrink: 0;
  border-radius: 9999px;
  outline: 2px solid transparent;
  outline-offset: 2px;
  transition:
    background-color 160ms var(--mac-ease, ease),
    color 160ms var(--mac-ease, ease),
    opacity 160ms var(--mac-ease, ease);
}

.rotta-voice-bar__btn {
  width: 36px;
  height: 36px;
  color: rgb(var(--slate-11));
  background: transparent;
}

.rotta-voice-bar__btn:hover:enabled {
  color: rgb(var(--slate-12));
  background: var(--mac-hover);
}

.rotta-voice-bar__btn:active:enabled {
  background: var(--mac-press);
}

.rotta-voice-bar__btn--resume,
.rotta-voice-bar__btn--resume:hover:enabled {
  color: rgb(var(--ruby-9));
}

.rotta-voice-bar__send {
  width: 44px;
  height: 44px;
  color: #fff;
  background: rgb(var(--teal-9));
  box-shadow: 0 1px 2px rgb(0 0 0 / 0.12);
}

.rotta-voice-bar__send:hover:enabled {
  background: rgb(var(--teal-10));
}

.rotta-voice-bar__send:active:enabled {
  background: rgb(var(--teal-10));
  transform: scale(0.94);
}

.rotta-voice-bar__btn:focus-visible,
.rotta-voice-bar__send:focus-visible {
  outline-color: var(--mac-focus);
}

.rotta-voice-bar__btn:disabled,
.rotta-voice-bar__send:disabled {
  cursor: default;
  opacity: 0.5;
}

.rotta-voice-bar__clock,
.rotta-voice-bar__time {
  display: inline-flex;
  align-items: center;
  flex-shrink: 0;
  gap: 6px;
  min-width: 2.75rem;
  font-size: 13px;
  line-height: 1;
  color: rgb(var(--slate-12));
}

.rotta-voice-bar__time {
  justify-content: flex-end;
  color: rgb(var(--slate-11));
}

.rotta-voice-bar__dot {
  width: 8px;
  height: 8px;
  border-radius: 9999px;
  background: rgb(var(--ruby-9));
  animation: rotta-voice-pulse 1.2s ease-in-out infinite;
}

.rotta-voice-bar__wave {
  flex: 1 1 auto;
  min-width: 0;
  height: 28px;
  overflow: hidden;
}

.rotta-voice-bar__wave--preview {
  cursor: pointer;
}

@keyframes rotta-voice-pulse {
  0%,
  100% {
    opacity: 1;
  }

  50% {
    opacity: 0.25;
  }
}

@media (prefers-reduced-motion: reduce) {
  .rotta-voice-bar__dot {
    animation: none;
  }
}

@media (max-width: 767px) {
  .rotta-voice-bar {
    gap: 4px;
    padding: 4px;
  }

  .rotta-voice-bar__btn,
  .rotta-voice-bar__send {
    width: 36px;
    height: 36px;
  }
}
</style>
