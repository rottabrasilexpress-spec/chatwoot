<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, nextTick, onMounted, ref, watch } from 'vue';
import { useAlert } from 'dashboard/composables';
import AudioTranscriptionAPI from 'dashboard/api/inbox/audioTranscription';
import { useVoiceCapture } from 'dashboard/composables/useVoiceCapture';
import { formatSeconds } from 'dashboard/helper/rottaAi';

// Where the agent writes or talks to the AI. A voice question works like a
// WhatsApp audio: record, pause, discard, send.
const props = defineProps({
  conversationId: { type: [Number, String], default: null },
  // The AI is answering: writing goes on, sending waits.
  busy: { type: Boolean, default: false },
  disabled: { type: Boolean, default: false },
});
const emit = defineEmits(['send']);
const draft = defineModel('draft', { type: String, default: '' });
const deep = defineModel('deep', { type: Boolean, default: false });

const field = ref(null);
const voice = useVoiceCapture();
const transcribing = ref(false);
const recordingFor = ref(null);
const canSend = computed(
  () => Boolean(draft.value.trim()) && !props.busy && !props.disabled
);

const MAX_HEIGHT = 168;
const fit = () => {
  if (!field.value) return;
  field.value.style.height = 'auto';
  field.value.style.height = `${Math.min(field.value.scrollHeight, MAX_HEIGHT)}px`;
};
const focus = () => field.value?.focus();
onMounted(fit);
watch(draft, () => nextTick(fit));

const send = () => {
  if (!canSend.value) return;
  emit('send', { text: draft.value, voiceSeconds: 0 });
};
const onEnter = event => {
  if (event.isComposing || event.shiftKey) return;
  event.preventDefault();
  send();
};

const startVoice = async () => {
  if (props.disabled || transcribing.value) return;
  recordingFor.value = props.conversationId;
  try {
    await voice.start();
  } catch (error) {
    useAlert(
      ['NotAllowedError', 'PermissionDeniedError'].includes(error?.name)
        ? 'O navegador não deixou usar o microfone. Libere no cadeado ao lado do endereço.'
        : 'Não encontrei um microfone para gravar.'
    );
  }
};
const discardVoice = () => {
  voice.discard();
  nextTick(focus);
};

const sendVoice = async () => {
  const conversationId = recordingFor.value;
  const audio = await voice.finish();
  if (!audio) {
    useAlert('Gravação muito curta. Grave de novo.');
    return;
  }
  transcribing.value = true;
  try {
    const { data } = await AudioTranscriptionAPI.create({
      conversationId,
      file: audio.file,
    });
    const text = data?.text?.trim();
    if (!text) {
      useAlert('Não ouvi nada nessa gravação.');
      return;
    }
    // Still answering, or another client on screen: the words wait here.
    if (props.busy || String(conversationId) !== String(props.conversationId)) {
      draft.value = [draft.value.trim(), text].filter(Boolean).join('\n');
      return;
    }
    emit('send', { text, voiceSeconds: audio.seconds });
  } catch {
    useAlert('Não consegui ouvir a gravação agora. Tente de novo.');
  } finally {
    transcribing.value = false;
  }
};

defineExpose({ focus });
</script>

<template>
  <div class="ai-composer">
    <div
      v-if="voice.active.value"
      class="ai-voice"
      role="group"
      aria-label="Gravação"
    >
      <button
        type="button"
        class="ai-round"
        aria-label="Descartar gravação"
        title="Descartar"
        @click="discardVoice"
      >
        <span class="i-lucide-trash-2 size-4" aria-hidden="true" />
      </button>
      <span class="ai-voice__time" role="timer">
        <i
          :class="{ 'is-on': voice.state.value === 'recording' }"
          aria-hidden="true"
        />
        {{ formatSeconds(voice.seconds.value) }}
      </span>
      <span class="ai-voice__wave" aria-hidden="true">
        <i
          v-for="(level, index) in voice.levels.value"
          :key="index"
          :style="{ transform: `scaleY(${Math.max(0.08, level)})` }"
        />
      </span>
      <button
        type="button"
        class="ai-round"
        :disabled="voice.state.value === 'asking'"
        :aria-label="
          voice.state.value === 'paused' ? 'Continuar gravando' : 'Pausar'
        "
        :title="voice.state.value === 'paused' ? 'Continuar' : 'Pausar'"
        @click="voice.state.value === 'paused' ? voice.resume() : voice.pause()"
      >
        <span
          :class="
            voice.state.value === 'paused' ? 'i-lucide-mic' : 'i-lucide-pause'
          "
          class="size-4"
          aria-hidden="true"
        />
      </button>
      <button
        type="button"
        class="ai-round is-send"
        :disabled="voice.state.value === 'asking'"
        aria-label="Enviar pergunta por voz"
        title="Enviar"
        @click="sendVoice"
      >
        <span class="i-lucide-arrow-up size-4.5" aria-hidden="true" />
      </button>
    </div>
    <div v-else class="ai-composer__box" @click.self="focus">
      <textarea
        ref="field"
        v-model="draft"
        rows="1"
        :disabled="disabled || transcribing"
        :placeholder="
          transcribing ? 'Ouvindo o que você disse…' : 'Peça qualquer coisa'
        "
        aria-label="Pergunta para a IA"
        @keydown.enter="onEnter"
      />
      <div class="ai-composer__bar">
        <button
          type="button"
          role="switch"
          class="ai-deep"
          :class="{ 'is-on': deep }"
          :aria-checked="deep"
          title="Usa um modelo mais forte. Demora um pouco mais."
          @click="deep = !deep"
        >
          <span class="i-lucide-brain size-3.5" aria-hidden="true" />
          Pensar mais
        </button>
        <span class="ai-composer__gap" />
        <button
          type="button"
          class="ai-round"
          :disabled="disabled || transcribing"
          aria-label="Perguntar por voz"
          title="Perguntar por voz"
          @click="startVoice"
        >
          <span
            :class="
              transcribing
                ? 'i-lucide-loader-circle animate-spin'
                : 'i-lucide-mic'
            "
            class="size-4"
            aria-hidden="true"
          />
        </button>
        <button
          type="button"
          class="ai-round is-send"
          :disabled="!canSend"
          aria-label="Enviar"
          title="Enviar"
          @click="send"
        >
          <span class="i-lucide-arrow-up size-4.5" aria-hidden="true" />
        </button>
      </div>
    </div>
  </div>
</template>

<style scoped>
.ai-composer {
  padding: 0.5rem 0.75rem calc(0.75rem + env(safe-area-inset-bottom));
}

.ai-composer__box,
.ai-voice {
  background: var(--f-card);
  border-radius: 1.375rem;
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 4px 14px rgb(60 40 20 / 0.07);
}

.ai-composer__box {
  padding: 0.625rem 0.5rem 0.5rem 0.875rem;
  cursor: text;
  transition: box-shadow 150ms ease;
}

.ai-composer__box:focus-within {
  box-shadow:
    0 0 0 1px var(--f-accent),
    0 0 0 4px var(--f-accent-soft);
}

.ai-composer textarea {
  display: block;
  width: 100%;
  height: auto;
  min-height: 1.5rem;
  max-height: 10.5rem;
  padding: 0 0.375rem 0 0 !important;
  margin: 0 !important;
  overflow-y: auto;
  font-size: 0.875rem !important;
  line-height: 1.5rem;
  color: var(--f-ink) !important;
  resize: none;
  background: transparent !important;
  border: 0 !important;
  outline: none !important;
  box-shadow: none !important;
}

.ai-composer textarea::placeholder {
  color: var(--f-ink-3);
}

.ai-composer__bar {
  display: flex;
  gap: 0.375rem;
  align-items: center;
  margin-top: 0.375rem;
}

.ai-composer__gap {
  flex: 1 1 auto;
}

.ai-deep {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
  height: 1.875rem;
  padding: 0 0.7rem;
  margin-left: -0.375rem;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-ink-2);
  background: var(--f-field);
  border: 0;
  border-radius: 999px;
  transition:
    color 150ms ease,
    background-color 150ms ease;
}

.ai-deep.is-on {
  color: var(--f-accent);
  background: var(--f-accent-soft);
}

.ai-round {
  display: grid;
  flex: 0 0 auto;
  width: 2rem;
  height: 2rem;
  padding: 0;
  place-items: center;
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
  border-radius: 999px;
  transition:
    background-color 150ms ease,
    transform 120ms var(--f-ease),
    opacity 150ms ease;
}

.ai-round:active:not(:disabled) {
  transform: scale(0.94);
}

.ai-round:disabled {
  opacity: 0.4;
}

.ai-round.is-send {
  color: #fff;
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #ba6b42),
    var(--rotta-accent-bottom, #a45730)
  );
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.22);
}

@media (hover: hover) and (pointer: fine) {
  .ai-round:hover:not(:disabled, .is-send) {
    background: var(--f-field);
  }
}

.ai-voice {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  padding: 0.5rem;
}

.ai-voice__time {
  display: inline-flex;
  flex: 0 0 auto;
  gap: 0.375rem;
  align-items: center;
  min-width: 3.25rem;
  font-size: 0.8125rem;
  font-weight: 600;
}

.ai-voice__time i {
  width: 0.5rem;
  height: 0.5rem;
  background: var(--f-ink-3);
  border-radius: 999px;
}

.ai-voice__time i.is-on {
  background: #d5483e;
  animation: ai-rec 1.2s ease-in-out infinite;
}

.ai-voice__wave {
  display: flex;
  flex: 1 1 auto;
  gap: 2px;
  align-items: center;
  justify-content: flex-end;
  height: 1.75rem;
  overflow: hidden;
}

.ai-voice__wave i {
  flex: 0 0 3px;
  height: 100%;
  background: var(--f-accent);
  border-radius: 999px;
  transform-origin: center;
}

@keyframes ai-rec {
  50% {
    opacity: 0.35;
  }
}

@media (max-width: 45rem), (pointer: coarse) {
  .ai-composer textarea {
    font-size: 1rem !important;
  }

  .ai-round {
    width: 2.5rem;
    height: 2.5rem;
  }

  .ai-deep {
    height: 2.25rem;
  }
}
</style>
