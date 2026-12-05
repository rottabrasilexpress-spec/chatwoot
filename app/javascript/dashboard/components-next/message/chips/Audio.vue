<script setup>
import {
  computed,
  onMounted,
  useTemplateRef,
  ref,
  getCurrentInstance,
} from 'vue';
import Icon from 'next/icon/Icon.vue';
import Avatar from 'next/avatar/Avatar.vue';
import { useMapGetter } from 'dashboard/composables/store';
import AudioTranscriptionApi from 'dashboard/api/inbox/audioTranscription';
import { transcriptCache } from './audioTranscriptCache.js';
import { useEmitter } from 'dashboard/composables/emitter';
import { emitter } from 'shared/helpers/mitt';
import { useMessageContext } from '../provider.js';
import { MESSAGE_TYPES } from '../constants.js';

const { attachment } = defineProps({
  attachment: {
    type: Object,
    required: true,
  },
  showTranscribedText: {
    type: Boolean,
    default: true,
  },
});

defineOptions({
  inheritAttrs: false,
});

const rawAudioURL = computed(
  () => attachment.dataUrl || attachment.data_url || ''
);
const playbackURL = computed(() => {
  if (!rawAudioURL.value) return '';

  try {
    const { origin } = window.location;
    const url = new URL(rawAudioURL.value, origin);
    const hostURL = window.chatwootConfig?.hostURL;
    if (
      url.pathname.startsWith('/rails/active_storage/blobs/redirect/') &&
      hostURL &&
      url.origin === new URL(hostURL, origin).origin
    ) {
      return new URL(url.pathname + url.search, origin).href;
    }
  } catch {
    // Leave an unrecognized URL for the browser to handle.
  }
  return rawAudioURL.value;
});

const { messageType, sender, conversationId, inboxId } = useMessageContext();

const TRANSCRIPT_PREVIEW_LENGTH = 200;
// Transcripts made on demand live for the session, so scrolling a message
// out of the virtual list and back does not lose (or re-bill) the text.
const transcriptKey = computed(() => attachment.id || rawAudioURL.value);
const transcript = ref(
  attachment.transcribedText || transcriptCache.get(transcriptKey.value) || ''
);
const transcribeState = ref('idle');
const transcribeError = ref('');
const isTranscriptExpanded = ref(false);
const isTranscriptLong = computed(
  () => transcript.value.length > TRANSCRIPT_PREVIEW_LENGTH
);
const displayedTranscript = computed(() => {
  const text = transcript.value;
  if (!isTranscriptLong.value || isTranscriptExpanded.value) return text;
  return `${text.slice(0, TRANSCRIPT_PREVIEW_LENGTH).trimEnd()}…`;
});

const TRANSCRIBE_ERRORS = {
  403: 'Transcrição indisponível: cadastre a chave da OpenAI em Configurações > Integrações > OpenAI.',
  424: 'A OpenAI recusou a chave cadastrada. Confira em Configurações > Integrações > OpenAI.',
  413: 'Este áudio é longo demais para transcrever.',
};

const transcriptionErrorMessage = error => {
  const status = error?.response?.status;
  if (TRANSCRIBE_ERRORS[status]) return TRANSCRIBE_ERRORS[status];
  if (error?.response?.data?.error === 'No speech detected')
    return 'Não foi possível identificar fala neste áudio.';
  return 'Não foi possível transcrever agora. Tente de novo.';
};

const transcribe = async () => {
  if (transcribeState.value === 'loading' || !playbackURL.value) return;
  transcribeState.value = 'loading';
  transcribeError.value = '';
  try {
    const response = await fetch(playbackURL.value, {
      credentials: 'same-origin',
    });
    if (!response.ok) throw new Error('audio_unavailable');
    const blob = await response.blob();
    const type = blob.type.startsWith('audio/') ? blob.type : 'audio/ogg';
    const name =
      attachment.fileName || attachment.file_name || `audio-${Date.now()}.ogg`;
    const { data } = await AudioTranscriptionApi.create({
      conversationId: conversationId?.value,
      file: new File([blob], name, { type }),
    });
    transcript.value = (data?.text || '').trim();
    transcriptCache.set(transcriptKey.value, transcript.value);
    transcribeState.value = 'idle';
  } catch (error) {
    transcribeState.value = 'error';
    transcribeError.value = transcriptionErrorMessage(error);
  }
};

// Our voice notes show the company photo (the WhatsApp inbox picture, or the
// Rotta mark); the customer's show their own photo, as on WhatsApp.
const COMPANY_NAME = 'Rotta Brasil Express';
const COMPANY_PHOTO = '/brand-assets/rottabrasil-mark.png';
const getInbox = useMapGetter('inboxes/getInbox');
const isOutgoing = computed(
  () => messageType?.value === MESSAGE_TYPES.OUTGOING
);
const companyPhoto = computed(() => {
  const findInbox = getInbox.value;
  const inbox =
    typeof findInbox === 'function' && inboxId?.value
      ? findInbox(inboxId.value)
      : null;
  return inbox?.avatar_url || COMPANY_PHOTO;
});
const avatarName = computed(() =>
  isOutgoing.value ? COMPANY_NAME : sender?.value?.name || ''
);
const avatarSrc = computed(() =>
  isOutgoing.value
    ? companyPhoto.value
    : sender?.value?.thumbnail || sender?.value?.avatar_url || ''
);

const audioPlayer = useTemplateRef('audioPlayer');

const isPlaying = ref(false);
const currentTime = ref(0);
const duration = ref(0);
const PLAYBACK_SPEEDS = [1, 1.5, 2];
const playbackSpeed = ref(1);
const waveformLabel = 'Posição do áudio';
const waveformBars = [
  24, 42, 31, 58, 38, 72, 46, 88, 54, 36, 64, 80, 48, 30, 62, 44, 76, 52, 34,
  68, 45, 84, 58, 38, 70, 48, 30, 56, 74, 42, 64, 36, 82, 50, 28, 60, 44, 72,
  34, 54, 40, 66, 32, 48, 27,
];

const { uid } = getCurrentInstance();

// MediaRecorder-produced WebM/Opus blobs lack a Duration header → <audio>.duration
// resolves to Infinity until we seek past the end, which forces the engine to
// scan the file and compute the real length. Safe no-op for files with a real
// duration already (mp3/m4a/etc).
const resolveStreamingDuration = () => {
  const el = audioPlayer.value;
  if (!el) return;
  const onTimeUpdate = () => {
    el.removeEventListener('timeupdate', onTimeUpdate);
    el.currentTime = 0;
    duration.value = el.duration;
  };
  el.addEventListener('timeupdate', onTimeUpdate);
  try {
    el.currentTime = Number.MAX_SAFE_INTEGER;
  } catch {
    el.removeEventListener('timeupdate', onTimeUpdate);
  }
};

const onLoadedMetadata = () => {
  const d = audioPlayer.value?.duration;
  if (!Number.isFinite(d)) {
    resolveStreamingDuration();
    return;
  }
  duration.value = d;
};

// There maybe a chance that the audioPlayer ref is not available
// When the onLoadMetadata is called, so we need to set the duration
// value when the component is mounted
onMounted(() => {
  const d = audioPlayer.value?.duration;
  if (Number.isFinite(d)) duration.value = d;
});

// Listen for global audio play events and pause if it's not this audio
useEmitter('pause_playing_audio', currentPlayingId => {
  if (currentPlayingId !== uid && isPlaying.value) {
    try {
      audioPlayer.value.pause();
    } catch {
      /* ignore pause errors */
    }
    isPlaying.value = false;
  }
});

const formatTime = time => {
  if (!time || !Number.isFinite(time)) return '0:00';
  const minutes = Math.floor(time / 60);
  const seconds = Math.floor(time % 60);
  return `${minutes}:${seconds.toString().padStart(2, '0')}`;
};

// WhatsApp shows the length at rest and the elapsed time while playing.
const displayedTime = computed(() =>
  formatTime(
    isPlaying.value || currentTime.value ? currentTime.value : duration.value
  )
);

const onTimeUpdate = () => {
  currentTime.value = audioPlayer.value?.currentTime;
};

const waveformProgress = computed(() => {
  if (!duration.value) return 0;
  return Math.min(100, (currentTime.value / duration.value) * 100);
});

const playbackSpeedLabel = computed(() => `${playbackSpeed.value}x`);

const audioActionLabel = computed(() =>
  isPlaying.value ? 'Pausar áudio' : 'Reproduzir áudio'
);

const onAudioError = () => {
  isPlaying.value = false;
  currentTime.value = 0;
};

const seekWaveform = event => {
  const bounds = event.currentTarget.getBoundingClientRect();
  const ratio = Math.max(
    0,
    Math.min(1, (event.clientX - bounds.left) / bounds.width)
  );
  const time = ratio * duration.value;
  if (!Number.isFinite(time)) return;
  audioPlayer.value.currentTime = time;
  currentTime.value = time;
};

const seek = event => {
  const time = Number(event.target.value);
  audioPlayer.value.currentTime = time;
  currentTime.value = time;
};

const changePlaybackSpeed = () => {
  const currentIndex = PLAYBACK_SPEEDS.indexOf(playbackSpeed.value);
  playbackSpeed.value =
    PLAYBACK_SPEEDS[(currentIndex + 1) % PLAYBACK_SPEEDS.length];
  if (audioPlayer.value) audioPlayer.value.playbackRate = playbackSpeed.value;
};

const playOrPause = async () => {
  const player = audioPlayer.value;
  if (!player) return;

  if (isPlaying.value) {
    player.pause();
    isPlaying.value = false;
  } else {
    // Emit event to pause all other audio
    emitter.emit('pause_playing_audio', uid);
    try {
      if (player.error) {
        const url = new URL(playbackURL.value, window.location.origin);
        if (
          url.origin === window.location.origin &&
          url.pathname.startsWith('/rails/active_storage/blobs/redirect/')
        ) {
          // A fresh redirect also refreshes expired storage URLs.
          url.searchParams.set('t', Date.now());
          player.src = url.href;
        }
        player.load();
      }
      await player.play();
      isPlaying.value = !player.error;
    } catch {
      isPlaying.value = false;
    }
  }
};

const onEnd = () => {
  isPlaying.value = false;
  currentTime.value = 0;
};
</script>

<template>
  <audio
    ref="audioPlayer"
    controls
    class="hidden"
    playsinline
    preload="metadata"
    :src="playbackURL"
    @loadedmetadata="onLoadedMetadata"
    @timeupdate="onTimeUpdate"
    @ended="onEnd"
    @error="onAudioError"
  />
  <div
    v-bind="$attrs"
    class="rotta-audio"
    :class="{ 'rotta-audio--outgoing': isOutgoing }"
  >
    <div class="rotta-audio__row">
      <div class="rotta-audio__lead">
        <Avatar :name="avatarName" :src="avatarSrc" :size="44" rounded-full />
        <span class="rotta-audio__mic" aria-hidden="true">
          <Icon icon="i-lucide-mic" class="size-3" />
        </span>
      </div>
      <button
        class="rotta-audio__play"
        type="button"
        :aria-label="audioActionLabel"
        @click="playOrPause"
      >
        <Icon
          :icon="isPlaying ? 'i-ri-pause-fill' : 'i-ri-play-fill'"
          class="size-6"
        />
      </button>
      <div class="rotta-audio__track">
        <div
          class="rotta-audio__waveform"
          role="slider"
          tabindex="0"
          :aria-valuemin="0"
          :aria-valuemax="duration || 0"
          :aria-valuenow="currentTime"
          :aria-label="waveformLabel"
          @click="seekWaveform"
        >
          <span
            v-for="(bar, index) in waveformBars"
            :key="index"
            class="rotta-audio__bar"
            :class="{
              'rotta-audio__bar--played':
                index / waveformBars.length < waveformProgress / 100,
            }"
            :style="{ height: `${bar}%` }"
          />
          <span
            class="rotta-audio__thumb"
            :style="{ left: `${waveformProgress}%` }"
            aria-hidden="true"
          />
          <input
            type="range"
            min="0"
            :max="duration"
            :value="currentTime"
            class="rotta-audio__range"
            @input="seek"
          />
        </div>
        <div class="rotta-audio__meta">
          <span class="rotta-audio__duration">{{ displayedTime }}</span>
          <button
            data-test="audio-speed"
            class="rotta-audio__speed"
            type="button"
            :aria-label="`Velocidade do áudio: ${playbackSpeedLabel}`"
            :title="`Velocidade do áudio: ${playbackSpeedLabel}`"
            @click="changePlaybackSpeed"
          >
            {{ playbackSpeedLabel }}
          </button>
        </div>
      </div>
    </div>

    <template v-if="showTranscribedText">
      <div v-if="transcript" class="rotta-audio__transcript">
        {{ displayedTranscript }}
        <button
          v-if="isTranscriptLong"
          type="button"
          class="rotta-audio__transcript-toggle"
          @click="isTranscriptExpanded = !isTranscriptExpanded"
        >
          {{
            isTranscriptExpanded
              ? $t('CONVERSATION.VOICE_CALL.TRANSCRIPT_SHOW_LESS')
              : $t('CONVERSATION.VOICE_CALL.TRANSCRIPT_SHOW_MORE')
          }}
        </button>
      </div>
      <template v-else>
        <button
          type="button"
          data-test="audio-transcribe"
          class="rotta-audio__transcribe"
          :disabled="transcribeState === 'loading'"
          @click="transcribe"
        >
          <Icon
            :icon="
              transcribeState === 'loading'
                ? 'i-lucide-loader-circle'
                : 'i-lucide-text'
            "
            class="size-3.5"
            :class="{ 'animate-spin': transcribeState === 'loading' }"
          />
          {{
            transcribeState === 'loading'
              ? 'Transcrevendo…'
              : 'Transcrever áudio'
          }}
        </button>
        <p
          v-if="transcribeState === 'error'"
          role="alert"
          class="rotta-audio__error"
        >
          {{ transcribeError }}
        </p>
      </template>
    </template>
  </div>
</template>

<style scoped>
.rotta-audio {
  display: flex;
  /* A fixed width: a percentage would follow the shrink-to-fit bubble and
     squeeze the waveform out of it. */
  width: 20rem;
  max-width: calc(100vw - 7rem);
  flex-direction: column;
  gap: 0.25rem;
  color: inherit;
}

.rotta-audio__row {
  display: flex;
  align-items: center;
  gap: 0.5rem;
  width: 100%;
}

.rotta-audio__lead {
  position: relative;
  flex: 0 0 auto;
}

.rotta-audio__mic {
  position: absolute;
  bottom: -2px;
  left: -2px;
  display: grid;
  width: 1.15rem;
  height: 1.15rem;
  place-items: center;
  color: #fff;
  background: #2781f6;
  border: 2px solid #fff;
  border-radius: 999px;
}

.rotta-audio--outgoing .rotta-audio__mic {
  background: #25a35a;
  border-color: #d9fdd3;
}

.rotta-audio__play {
  display: grid;
  flex: 0 0 auto;
  width: 2rem;
  height: 2rem;
  place-items: center;
  color: #54656f;
  background: transparent;
  border: 0;
  border-radius: 999px;
  cursor: pointer;
}

.rotta-audio__play:hover {
  color: #111b21;
  background: rgb(11 20 26 / 0.06);
}

.rotta-audio__play:focus-visible,
.rotta-audio__transcribe:focus-visible,
.rotta-audio__speed:focus-visible {
  outline: 2px solid #2781f6;
  outline-offset: 2px;
}

.rotta-audio__track {
  display: flex;
  flex: 1 1 auto;
  min-width: 0;
  flex-direction: column;
}

.rotta-audio__waveform {
  position: relative;
  display: flex;
  align-items: center;
  gap: 2px;
  height: 1.75rem;
  cursor: pointer;
}

.rotta-audio__bar {
  flex: 1 1 0;
  min-width: 2px;
  max-width: 3px;
  background: #b4bec4;
  border-radius: 99px;
}

.rotta-audio__bar--played {
  background: #54656f;
}

.rotta-audio__thumb {
  position: absolute;
  top: 50%;
  z-index: 1;
  width: 0.8rem;
  height: 0.8rem;
  background: #2781f6;
  border-radius: 999px;
  transform: translate(-50%, -50%);
  pointer-events: none;
}

.rotta-audio--outgoing .rotta-audio__thumb {
  background: #25a35a;
}

.rotta-audio__range {
  position: absolute;
  inset: 0;
  z-index: 2;
  width: 100%;
  height: 100%;
  margin: 0;
  cursor: pointer;
  opacity: 0;
}

.rotta-audio__meta {
  display: flex;
  align-items: center;
  gap: 0.375rem;
}

.rotta-audio__duration {
  color: #667781;
  font-size: 0.6875rem;
  font-variant-numeric: tabular-nums;
}

.rotta-audio__speed {
  padding: 0 0.35rem;
  color: #54656f;
  font-size: 0.6875rem;
  font-variant-numeric: tabular-nums;
  font-weight: 600;
  background: rgb(11 20 26 / 0.06);
  border: 0;
  border-radius: 999px;
  cursor: pointer;
}

.rotta-audio__speed:hover {
  background: rgb(11 20 26 / 0.1);
}

.rotta-audio__transcribe {
  display: inline-flex;
  align-self: flex-start;
  align-items: center;
  gap: 0.3rem;
  margin-top: 0.125rem;
  padding: 0.2rem 0.55rem;
  color: #2781f6;
  font-size: 0.75rem;
  font-weight: 600;
  background: rgb(39 129 246 / 0.08);
  border: 0;
  border-radius: 999px;
  cursor: pointer;
}

.rotta-audio--outgoing .rotta-audio__transcribe {
  color: #1d7a45;
  background: rgb(37 163 90 / 0.12);
}

.rotta-audio__transcribe:hover:not(:disabled) {
  filter: brightness(0.95);
}

.rotta-audio__transcribe:disabled {
  cursor: progress;
  opacity: 0.75;
}

.rotta-audio__transcript {
  margin-top: 0.125rem;
  padding: 0.45rem 0.6rem;
  color: #111b21;
  font-size: 0.8125rem;
  line-height: 1.45;
  overflow-wrap: anywhere;
  background: rgb(11 20 26 / 0.05);
  border-radius: 8px;
}

.rotta-audio__transcript-toggle {
  display: block;
  margin-top: 0.2rem;
  padding: 0;
  color: #54656f;
  font-weight: 600;
  background: transparent;
  border: 0;
  cursor: pointer;
}

.rotta-audio__error {
  margin: 0;
  color: #b42318;
  font-size: 0.75rem;
}

@media (prefers-reduced-motion: reduce) {
  .rotta-audio__transcribe .animate-spin {
    animation: none;
  }
}
</style>
