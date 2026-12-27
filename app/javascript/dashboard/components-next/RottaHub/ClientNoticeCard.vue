<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onBeforeUnmount, ref } from 'vue';
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import {
  clientNotice,
  isReminderTime,
  noticeStatus,
  signingReminder,
} from 'dashboard/helper/hubClientNotice';
import { whatsappParts } from 'dashboard/helper/driverGroup';
import { SIGNING_VIDEO, withVideoLine } from 'dashboard/helper/signingVideo';

// The ready message telling the client that a document is waiting for their
// signature, as it will look on WhatsApp. It goes to the message field:
// sending is always the agent's click.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  doc: { type: Object, required: true },
  docKey: { type: String, required: true },
  conversationId: { type: [Number, String], default: null },
  isConversationOpen: { type: Boolean, default: false },
  // The calendar already has this move as delivered.
  delivered: { type: Boolean, default: false },
  // { from, to, driver }: makes the first message about this move.
  move: { type: Object, default: null },
});
const emit = defineEmits(['insert', 'insertVideo', 'openConversation']);

const status = computed(() =>
  noticeStatus(props.docKey, props.doc, props.contact?.phone_number)
);
// After the first day the client already had the first message.
const isReminder = computed(() => isReminderTime(props.doc));
const text = computed(() => {
  const { contact, doc, docKey, delivered, move } = props;
  const write = isReminder.value ? signingReminder : clientNotice;
  return write(docKey, { name: contact?.name, doc, delivered, move });
});
// The video is about the contract. The bubble shows the two together, as they
// arrive on WhatsApp.
const hasVideo = computed(() => props.docKey === 'contract');
const full = computed(() =>
  hasVideo.value ? withVideoLine(text.value) : text.value
);
const parts = computed(() => whatsappParts(full.value));
const isPlaying = ref(false);
const signedText = computed(() =>
  props.doc.state === 'signed'
    ? 'O cliente já assinou. Não precisa avisar.'
    : 'O cliente já assinou. Falta só o motorista.'
);

const copied = ref(false);
let timer = null;
const copy = async () => {
  try {
    await copyTextToClipboard(text.value);
    copied.value = true;
    clearTimeout(timer);
    timer = setTimeout(() => {
      copied.value = false;
    }, 1800);
  } catch (error) {
    useAlert('Não foi possível copiar o texto.');
  }
};
onBeforeUnmount(() => clearTimeout(timer));
</script>

<template>
  <section
    v-if="status"
    class="notice"
    :class="{ 'is-slim': status !== 'send' }"
    aria-labelledby="hub-notice-title"
  >
    <template v-if="status === 'send'">
      <header class="notice__head">
        <span class="notice__app" aria-hidden="true">
          <span class="i-ph-whatsapp-logo-fill size-5" />
        </span>
        <div class="min-w-0">
          <h3 id="hub-notice-title">
            {{ isReminder ? 'Lembrar o cliente' : 'Avisar o cliente' }}
          </h3>
          <p>O texto já está pronto. Você confere e envia.</p>
        </div>
      </header>
      <div class="notice__actions">
        <button
          v-if="isConversationOpen"
          type="button"
          class="fin-btn is-good"
          @click="hasVideo ? emit('insertVideo', full) : emit('insert', text)"
        >
          <span
            class="size-4"
            :class="
              hasVideo
                ? 'i-lucide-clapperboard'
                : 'i-lucide-message-square-text'
            "
            aria-hidden="true"
          />
          {{ hasVideo ? 'Pôr mensagem e vídeo' : 'Pôr no campo de mensagem' }}
        </button>
        <button
          v-else-if="conversationId"
          type="button"
          class="fin-btn is-good"
          @click="emit('openConversation')"
        >
          <span class="i-lucide-message-circle size-4" aria-hidden="true" />
          Abrir a conversa
        </button>
        <template v-if="hasVideo && isConversationOpen">
          <button type="button" class="fin-btn" @click="emit('insert', text)">
            Só a mensagem
          </button>
          <button type="button" class="fin-btn" @click="emit('insertVideo')">
            Só o vídeo
          </button>
        </template>
        <button type="button" class="fin-btn" @click="copy">
          <span
            class="size-4"
            :class="copied ? 'i-lucide-check' : 'i-lucide-copy'"
            aria-hidden="true"
          />
          <span aria-live="polite">
            {{ copied ? 'Copiado' : hasVideo ? 'Copiar texto' : 'Copiar' }}
          </span>
        </button>
      </div>
      <div class="notice__wall">
        <div class="notice__bubble" :class="{ 'has-video': hasVideo }">
          <template v-if="hasVideo">
            <!-- eslint-disable-next-line vuejs-accessibility/media-has-caption -->
            <video
              v-if="isPlaying"
              class="notice__video"
              :src="SIGNING_VIDEO.url"
              :poster="SIGNING_VIDEO.poster"
              controls
              autoplay
              playsinline
            />
            <button
              v-else
              type="button"
              class="notice__video notice__poster"
              aria-label="Assistir ao vídeo: como assinar pelo celular"
              @click="isPlaying = true"
            >
              <img :src="SIGNING_VIDEO.poster" alt="" />
              <span class="notice__play" aria-hidden="true">
                <span class="i-ph-play-fill size-5" />
              </span>
              <span class="notice__time">
                <span class="i-ph-video-camera-fill size-3" />
                {{ SIGNING_VIDEO.length }}
              </span>
            </button>
          </template>
          <p>
            <template v-for="(part, index) in parts" :key="index">
              <strong v-if="part.bold">{{ part.text }}</strong>
              <template v-else>{{ part.text }}</template>
            </template>
          </p>
        </div>
      </div>
    </template>
    <p v-else-if="status === 'signed'" id="hub-notice-title">
      <span class="i-lucide-circle-check size-4 is-good" aria-hidden="true" />
      {{ signedText }}
    </p>
    <p v-else id="hub-notice-title">
      <span class="i-lucide-phone-off size-4 is-bad" aria-hidden="true" />
      O texto de aviso fica guardado até o envio ir para o número certo.
    </p>
  </section>
</template>

<style scoped>
.notice {
  --n-wall: var(--rotta-wall, #ece3d5);
  --n-bubble: var(--rotta-wall-out, #dbe8c9);
  --n-bubble-ink: var(--rotta-ink, #22301b);

  min-width: 0;
  overflow: hidden;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

:global(.dark .notice) {
  --n-wall: var(--rotta-wall, #15130f);
  --n-bubble: var(--rotta-wall-out, #33462b);
  --n-bubble-ink: var(--rotta-ink, #eef4e6);
}

.notice.is-slim > p {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  padding: 0.75rem 1rem;
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.4;
  color: var(--f-ink-2);
}

.notice.is-slim > p > span {
  flex: 0 0 auto;
}

.is-good {
  color: var(--f-sage);
}

.is-bad {
  color: var(--f-brick);
}

.notice__head {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  padding: 0.875rem 1rem 0.75rem;
}

.notice__app {
  display: grid;
  flex: 0 0 auto;
  width: 2.25rem;
  height: 2.25rem;
  place-items: center;
  color: #fff;
  background: linear-gradient(180deg, #4fb878, #2f8f57);
  border-radius: 0.625rem;
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.3);
}

.notice__head h3 {
  margin: 0;
  font-size: 0.9375rem;
  font-weight: 650;
  letter-spacing: -0.01em;
}

.notice__head p {
  margin: 0;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.notice__wall {
  display: flex;
  justify-content: flex-end;
  padding: 0.875rem;
  background: var(--n-wall);
}

.notice__bubble {
  width: min(100%, 25rem);
  padding: 0.625rem 0.75rem;
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.45;
  color: var(--n-bubble-ink);
  overflow-wrap: anywhere;
  white-space: pre-wrap;
  background: var(--n-bubble);
  border-radius: 0.875rem 0.25rem 0.875rem 0.875rem;
  box-shadow: 0 1px 1px rgb(60 45 30 / 0.14);
}

.notice__bubble p {
  margin: 0;
}

.notice__bubble.has-video {
  width: min(100%, 19rem);
  padding: 0.25rem;
}

.notice__bubble.has-video p {
  padding: 0.5rem 0.5rem 0.375rem;
}

.notice__video {
  display: block;
  width: 100%;
  background: #0b2446;
  border-radius: 0.6875rem 0.125rem 0.375rem 0.375rem;
}

video.notice__video {
  max-height: 26rem;
}

.notice__poster {
  position: relative;
  height: 11rem;
  padding: 0;
  overflow: hidden;
  cursor: pointer;
}

.notice__poster:focus-visible {
  outline: 2px solid var(--f-accent);
  outline-offset: 2px;
}

.notice__poster img {
  width: 100%;
  height: 100%;
  object-fit: cover;
}

.notice__play {
  position: absolute;
  top: 50%;
  left: 50%;
  display: grid;
  width: 3rem;
  height: 3rem;
  place-items: center;
  color: #fff;
  background: rgb(10 16 28 / 0.62);
  border-radius: 999px;
  transform: translate(-50%, -50%);
  transition: transform 160ms cubic-bezier(0.23, 1, 0.32, 1);
}

.notice__poster:active .notice__play {
  transform: translate(-50%, -50%) scale(0.94);
}

.notice__time {
  position: absolute;
  bottom: 0.375rem;
  left: 0.5rem;
  display: flex;
  gap: 0.25rem;
  align-items: center;
  font-size: 0.6875rem;
  color: #fff;
  text-shadow: 0 1px 2px rgb(0 0 0 / 0.7);
}

.notice__bubble strong {
  font-weight: 650;
}

.notice__actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  padding: 0 1rem 0.875rem;
}

/* Side by side; when they do not fit, each takes a whole line. */
.notice__actions .fin-btn {
  flex: 1 1 auto;
  min-height: 2.375rem;
}

.notice__actions .fin-btn:first-child {
  flex: 999 1 14rem;
}
</style>
