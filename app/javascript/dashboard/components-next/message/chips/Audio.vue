<script setup>
import {
  computed,
  onMounted,
  onBeforeUnmount,
  useTemplateRef,
  ref,
  getCurrentInstance,
} from 'vue';
import { cachedPeaks, loadPeaks, resamplePeaks } from './audioWaveform.js';
import Icon from 'next/icon/Icon.vue';
import Avatar from 'next/avatar/Avatar.vue';
import { useMapGetter } from 'dashboard/composables/store';
import AudioTranscriptionApi from 'dashboard/api/inbox/audioTranscription';
import { transcriptCache } from './audioTranscriptCache.js';
import { useEmitter } from 'dashboard/composables/emitter';
import { emitter } from 'shared/helpers/mitt';
import { useMessageContext } from '../provider.js';
import { MESSAGE_TYPES } from '../constants.js';
import { selectNextVoiceNote } from '../helpers/rottaMessageUi';
import { isVoiceNotePlayed, markVoiceNotePlayed } from './voiceNotePlayed.js';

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

// Search results show voice notes outside a message: no context there.
const readMessageContext = () => {
  try {
    return useMessageContext();
  } catch {
    return {};
  }
};
const {
  messageType,
  sender,
  conversationId,
  inboxId,
  id: messageId,
} = readMessageContext();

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
  403: 'Transcrição indisponível: nenhuma chave de transcrição está configurada no servidor.',
  424: 'O serviço de transcrição recusou a chave configurada no servidor.',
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

// WhatsApp marks a customer's voice note as new (accent dot and mic) until
// someone here plays it. Remembered in this browser.
const playedKey = computed(() => attachment.id || rawAudioURL.value);
const hasBeenPlayed = ref(isVoiceNotePlayed(playedKey.value));
const isUnplayed = computed(
  () => messageType?.value === MESSAGE_TYPES.INCOMING && !hasBeenPlayed.value
);

const isPlaying = ref(false);
const currentTime = ref(0);
const duration = ref(0);
const PLAYBACK_SPEEDS = [1, 1.5, 2];
const playbackSpeed = ref(1);
const waveformLabel = 'Posição do áudio';

// The bars follow the recording's real loudness, and only as many as fit
// the bubble are drawn (3px bar + 2px gap), so narrow phones never overflow.
const BAR_STEP = 5;
const MIN_BARS = 8;
const MAX_BARS = 60;
const waveformEl = ref(null);
const rootEl = ref(null);
const barCount = ref(28);
const peaks = ref(cachedPeaks(transcriptKey.value));
// Until the file is read (or if it cannot be), a low, even line: no made-up
// speech pattern.
const RESTING_PEAKS = Array.from(
  { length: 60 },
  (_, i) => 0.22 + 0.08 * Math.sin(i * 1.7) * Math.sin(i * 0.45)
);
const waveformBars = computed(() =>
  resamplePeaks(peaks.value || RESTING_PEAKS, barCount.value).map(level =>
    Math.round(Math.max(0.12, level) * 100)
  )
);

let resizeObserver = null;
let visibilityObserver = null;

const fitBars = () => {
  const width = waveformEl.value?.clientWidth || 0;
  if (!width) return;
  barCount.value = Math.max(
    MIN_BARS,
    Math.min(MAX_BARS, Math.floor((width + 2) / BAR_STEP))
  );
};

const readWaveform = async () => {
  if (peaks.value || !playbackURL.value) return;
  const result = await loadPeaks(transcriptKey.value, playbackURL.value);
  if (result) peaks.value = result;
};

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

  fitBars();
  if (typeof ResizeObserver !== 'undefined' && waveformEl.value) {
    resizeObserver = new ResizeObserver(fitBars);
    resizeObserver.observe(waveformEl.value);
  }
  // Read the file only when the note scrolls into view.
  if (typeof IntersectionObserver !== 'undefined' && rootEl.value) {
    visibilityObserver = new IntersectionObserver(entries => {
      if (!entries.some(entry => entry.isIntersecting)) return;
      visibilityObserver?.disconnect();
      visibilityObserver = null;
      readWaveform();
    });
    visibilityObserver.observe(rootEl.value);
  } else {
    readWaveform();
  }
});

onBeforeUnmount(() => {
  resizeObserver?.disconnect();
  visibilityObserver?.disconnect();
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

// Playing or paused midway: the speed pill takes the photo's place.
const isActive = computed(() => isPlaying.value || currentTime.value > 0);

const transcribeLabel = computed(() =>
  transcribeState.value === 'loading' ? 'Transcrevendo…' : 'Transcrever'
);

// Nothing below the player: the bubble's time sits on the duration line,
// as on WhatsApp.
const isCompact = computed(
  () => !transcript.value && transcribeState.value !== 'error'
);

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
      if (isPlaying.value && !hasBeenPlayed.value) {
        hasBeenPlayed.value = true;
        markVoiceNotePlayed(playedKey.value);
      }
    } catch {
      isPlaying.value = false;
    }
  }
};

// WhatsApp goes on to the next voice note: the next audio of the same
// message first, then the first audio of the very next message when it
// comes from the same sender.
const audioKey = computed(() => String(playedKey.value || ''));

const findNextVoiceNote = () => {
  const host = rootEl.value?.closest?.('.message-bubble-container');
  const list = host?.closest?.('.rotta-message-list');
  if (!host || !list) return null;
  const items = [];
  list.querySelectorAll('.message-bubble-container').forEach(element => {
    const base = {
      messageId: element.dataset.messageId,
      senderKey: element.dataset.senderKey || '',
    };
    const audios = element.querySelectorAll('.rotta-audio[data-audio-key]');
    if (!audios.length) {
      items.push({ ...base, audioKey: null });
      return;
    }
    audios.forEach(audio =>
      items.push({ ...base, audioKey: audio.dataset.audioKey })
    );
  });
  return selectNextVoiceNote(items, {
    messageId: host.dataset.messageId,
    audioKey: audioKey.value,
  });
};

const onEnd = () => {
  isPlaying.value = false;
  currentTime.value = 0;
  if (!messageId?.value) return;
  const target = findNextVoiceNote();
  if (target) emitter.emit('rotta_play_voice_note', target);
};

useEmitter('rotta_play_voice_note', target => {
  if (!messageId?.value || !target) return;
  if (String(messageId.value) !== String(target.messageId)) return;
  if (audioKey.value !== String(target.audioKey)) return;
  if (isPlaying.value) return;
  playOrPause();
});

const SEEK_STEP = 5;
const seekBy = delta => {
  const player = audioPlayer.value;
  if (!player || !duration.value) return;
  const time = Math.max(
    0,
    Math.min(duration.value, (player.currentTime || 0) + delta)
  );
  player.currentTime = time;
  currentTime.value = time;
};

const onWaveformKeydown = event => {
  if (event.key === 'ArrowRight') {
    event.preventDefault();
    seekBy(SEEK_STEP);
  } else if (event.key === 'ArrowLeft') {
    event.preventDefault();
    seekBy(-SEEK_STEP);
  } else if (event.key === ' ' || event.key === 'Enter') {
    event.preventDefault();
    playOrPause();
  }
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
    ref="rootEl"
    class="rotta-audio"
    :data-audio-key="audioKey || undefined"
    :class="{
      'rotta-audio--outgoing': isOutgoing,
      'rotta-audio--compact': isCompact,
      'rotta-audio--unplayed': isUnplayed,
    }"
  >
    <div class="rotta-audio__row">
      <div class="rotta-audio__lead">
        <!-- As on WhatsApp: the photo at rest, the speed pill while playing. -->
        <button
          v-if="isActive"
          data-test="audio-speed"
          class="rotta-audio__speed"
          type="button"
          :aria-label="`Velocidade do áudio: ${playbackSpeedLabel}`"
          :title="`Velocidade do áudio: ${playbackSpeedLabel}`"
          @click="changePlaybackSpeed"
        >
          {{ playbackSpeedLabel }}
        </button>
        <template v-else>
          <Avatar :name="avatarName" :src="avatarSrc" :size="52" rounded-full />
          <span class="rotta-audio__mic" aria-hidden="true">
            <span class="i-ri-mic-fill size-4" />
          </span>
        </template>
      </div>
      <button
        class="rotta-audio__play"
        type="button"
        :aria-label="audioActionLabel"
        @click="playOrPause"
      >
        <Icon
          :icon="isPlaying ? 'i-ri-pause-fill' : 'i-ri-play-fill'"
          class="size-8"
        />
      </button>
      <div class="rotta-audio__track">
        <div
          ref="waveformEl"
          class="rotta-audio__waveform"
          role="slider"
          tabindex="0"
          :aria-valuemin="0"
          :aria-valuemax="duration || 0"
          :aria-valuenow="currentTime"
          :aria-label="waveformLabel"
          :aria-valuetext="displayedTime"
          @click="seekWaveform"
          @keydown="onWaveformKeydown"
        >
          <span
            v-for="(bar, index) in waveformBars"
            :key="index"
            class="rotta-audio__bar"
            :class="{
              'rotta-audio__bar--played':
                (index + 0.5) / waveformBars.length <= waveformProgress / 100,
            }"
            :style="{ height: `${bar}%` }"
          />
          <span
            class="rotta-audio__thumb"
            :style="{ '--progress': waveformProgress / 100 }"
            aria-hidden="true"
          />
          <input
            type="range"
            min="0"
            :max="duration"
            :value="currentTime"
            class="rotta-audio__range"
            tabindex="-1"
            aria-hidden="true"
            @input="seek"
          />
        </div>
        <div class="rotta-audio__meta">
          <span class="rotta-audio__duration">{{ displayedTime }}</span>
          <span
            v-if="isUnplayed"
            class="rotta-audio__new"
            role="img"
            :aria-label="$t('ROTTA_MESSAGE.AUDIO.UNPLAYED')"
            :title="$t('ROTTA_MESSAGE.AUDIO.UNPLAYED')"
          />
          <button
            v-if="showTranscribedText && !transcript"
            type="button"
            data-test="audio-transcribe"
            class="rotta-audio__transcribe"
            :disabled="transcribeState === 'loading'"
            :title="transcribeLabel"
            :aria-label="transcribeLabel"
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
            <span class="rotta-audio__transcribe-text">
              {{ transcribeLabel }}
            </span>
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
      <p
        v-else-if="transcribeState === 'error'"
        role="alert"
        class="rotta-audio__error"
      >
        {{ transcribeError }}
      </p>
    </template>
  </div>
</template>

<style scoped>
.rotta-audio {
  /* Muted palette: grey bars, the accent only for what is new. */
  --rotta-audio-dot: rgb(var(--slate-9));
  --rotta-audio-bar: rgb(var(--slate-12) / 0.22);
  --rotta-audio-bar-played: rgb(var(--slate-12) / 0.62);
  --rotta-audio-bubble: rgb(var(--solid-1));
  --rotta-audio-mic: rgb(var(--slate-10));

  display: flex;
  /* A fixed width like WhatsApp's voice note: a percentage would follow the
     shrink-to-fit bubble and squeeze the waveform. */
  width: 336px;
  /* The message list is a size container: keep clear of the outgoing
     bubble's side margin when the chat column is narrow. */
  max-width: min(calc(100vw - 6rem), calc(100cqw - 120px));
  flex-direction: column;
  gap: 0.25rem;
  color: inherit;
}

.rotta-audio--outgoing {
  --rotta-audio-bubble: rgb(var(--solid-blue));
}

.rotta-audio--unplayed {
  --rotta-audio-dot: rgb(var(--blue-9));
  --rotta-audio-mic: rgb(var(--blue-9));
}

:global(.dark) .rotta-audio:not(.rotta-audio--outgoing) {
  --rotta-audio-bubble: rgb(var(--solid-2));
}

.rotta-audio__new {
  width: 0.4375rem;
  height: 0.4375rem;
  flex: 0 0 auto;
  background: rgb(var(--blue-9));
  border-radius: 999px;
}

.rotta-audio__row {
  display: flex;
  align-items: center;
  gap: 12px;
  width: 100%;
  padding-top: 0.125rem;
}

/* Sized in px to match the 52px avatar whatever the root font size. */
.rotta-audio__lead {
  position: relative;
  display: grid;
  flex: 0 0 auto;
  width: 52px;
  height: 52px;
  place-items: center;
}

.rotta-audio__mic {
  position: absolute;
  right: -0.25rem;
  bottom: -0.125rem;
  display: grid;
  width: 1.25rem;
  height: 1.25rem;
  place-items: center;
  color: var(--rotta-audio-mic);
  background: var(--rotta-audio-bubble);
  border-radius: 999px;
}

.rotta-audio__play {
  display: grid;
  flex: 0 0 auto;
  width: 2.25rem !important;
  height: 2.25rem !important;
  margin: 0 !important;
  padding: 0 !important;
  place-items: center;
  color: rgb(var(--slate-11));
  background: transparent;
  border: 0;
  border-radius: 999px;
  cursor: pointer;
  transition: color 150ms var(--mac-ease, ease);
}

.rotta-audio__play:hover {
  color: rgb(var(--slate-12));
}

.rotta-audio__play:focus-visible,
.rotta-audio__transcribe:focus-visible,
.rotta-audio__speed:focus-visible {
  outline: 2px solid var(--mac-focus);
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
  justify-content: space-between;
  gap: 2px;
  height: 1.75rem;
  /* Same height as the duration line below, so the waveform lines up with
     the play button. */
  margin-top: 1.25rem;
  /* The bar count follows the width; this only guards a resize in flight. */
  overflow: hidden;
  cursor: pointer;
}

.rotta-audio__bar {
  flex: 0 0 3px;
  width: 3px;
  min-height: 3px;
  transition: height 0.2s ease;
  background: var(--rotta-audio-bar);
  border-radius: 99px;
}

.rotta-audio__bar--played {
  background: var(--rotta-audio-bar-played);
}

/* The dot travels inside the waveform, never over the play button. */
.rotta-audio__thumb {
  position: absolute;
  top: 50%;
  left: calc(0.40625rem + (100% - 0.8125rem) * var(--progress, 0));
  z-index: 1;
  width: 0.8125rem;
  height: 0.8125rem;
  background: var(--rotta-audio-dot);
  border-radius: 999px;
  transform: translate(-50%, -50%);
  pointer-events: none;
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
  gap: 0.5rem;
  min-height: 1.75rem;
  margin-top: 0.125rem;
}

/* Leaves room for the bubble's time and ticks, pulled onto this line. */
.rotta-audio--compact .rotta-audio__meta {
  padding-inline-end: 4.25rem;
}

.rotta-audio__duration {
  color: rgb(var(--slate-10));
  font-size: 11px;
  line-height: 1;
  font-variant-numeric: tabular-nums;
}

.rotta-audio__speed {
  display: grid;
  min-width: 2.5rem;
  height: 1.625rem;
  margin: 0 !important;
  padding: 0 0.5rem !important;
  place-items: center;
  color: #fff;
  font-size: 0.8125rem;
  font-variant-numeric: tabular-nums;
  font-weight: 700;
  background: rgb(var(--slate-9));
  border: 0;
  border-radius: 999px;
  cursor: pointer;
}

.rotta-audio__speed:hover {
  background: rgb(var(--slate-10));
}

/* A visible pill, so the whole clickable area shows before the pointer
   gets there; the bubble's time row lets clicks through (MessageList). */
.rotta-audio__transcribe {
  position: relative;
  z-index: 1;
  display: inline-flex;
  align-items: center;
  gap: 0.3rem;
  min-height: 1.625rem;
  margin: 0 !important;
  padding: 0 0.65rem !important;
  color: rgb(var(--blue-11));
  font-size: 0.75rem;
  font-weight: 600;
  line-height: 1;
  white-space: nowrap;
  background: rgb(var(--blue-9) / 0.1);
  border: 0;
  border-radius: 999px;
  cursor: pointer;
  transition:
    background-color 0.15s ease,
    transform 0.1s ease;
}

.rotta-audio__transcribe:hover:not(:disabled) {
  background: rgb(var(--blue-9) / 0.18);
}

.rotta-audio__transcribe:active:not(:disabled) {
  transform: scale(0.96);
}

.rotta-audio--outgoing .rotta-audio__transcribe {
  color: rgb(var(--blue-11));
  background: rgb(var(--blue-9) / 0.14);
}

.rotta-audio--outgoing .rotta-audio__transcribe:hover:not(:disabled) {
  background: rgb(var(--blue-9) / 0.22);
}

/* Narrow chats (phones): icon only, so it never runs into the time. */
@container (max-width: 400px) {
  .rotta-audio__transcribe-text {
    display: none;
  }
}

.rotta-audio__transcribe:disabled {
  cursor: progress;
  opacity: 0.75;
}

.rotta-audio__transcript {
  margin-top: 0.125rem;
  padding: 0.45rem 0.6rem;
  color: rgb(var(--slate-12));
  font-size: 0.8125rem;
  line-height: 1.45;
  overflow-wrap: anywhere;
  background: rgb(var(--slate-12) / 0.05);
  border-radius: 8px;
}

.rotta-audio__transcript-toggle {
  display: block;
  margin-top: 0.2rem;
  padding: 0;
  color: rgb(var(--slate-11));
  font-weight: 600;
  background: transparent;
  border: 0;
  cursor: pointer;
}

.rotta-audio__error {
  margin: 0;
  color: rgb(var(--ruby-11));
  font-size: 0.75rem;
}

@media (prefers-reduced-motion: reduce) {
  .rotta-audio__transcribe .animate-spin {
    animation: none;
  }

  .rotta-audio__bar,
  .rotta-audio__transcribe {
    transition: none;
  }
}
</style>
