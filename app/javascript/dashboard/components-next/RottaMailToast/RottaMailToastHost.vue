<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
// New e-mail notification: a macOS-style card in the bottom-right corner,
// shown when an e-mail reaches the Rotta Gmail inbox. Click opens it.
import { onBeforeUnmount, onMounted, ref } from 'vue';
import { useRouter } from 'vue-router';
import { useStore } from 'vuex';
import { emitter } from 'shared/helpers/mitt';
import {
  documentIn,
  isEmailInbox,
  plainSnippet,
  senderLabel,
} from 'dashboard/routes/dashboard/gmail/gmailHelpers';

const MAX = 3;
const LIFETIME = 8000;

const store = useStore();
const router = useRouter();
const toasts = ref([]);
const timers = new Map();

const dismiss = id => {
  clearTimeout(timers.get(id));
  timers.delete(id);
  toasts.value = toasts.value.filter(toast => toast.id !== id);
};

const schedule = id => {
  clearTimeout(timers.get(id));
  timers.set(
    id,
    setTimeout(() => dismiss(id), LIFETIME)
  );
};

const pause = id => clearTimeout(timers.get(id));

let inboxesFetch = null;
const findInbox = async id => {
  const known = store.getters['inboxes/getInbox']?.(id);
  if (known?.id) return known;
  // The inbox list may not be loaded yet (first page opened was not a chat).
  inboxesFetch = inboxesFetch || store.dispatch('inboxes/get').catch(() => {});
  await inboxesFetch;
  return store.getters['inboxes/getInbox']?.(id);
};

const onMessage = async data => {
  if (!data || data.message_type !== 0 || data.private) return;
  const inbox = await findInbox(data.inbox_id);
  if (!isEmailInbox(inbox)) return;
  const sender = data.sender || {};
  const email = data.content_attributes?.email || {};
  const body = email.text_content?.full || data.content;
  const id = data.id;
  if (toasts.value.some(toast => toast.id === id)) return;
  toasts.value = [
    {
      id,
      conversationId: data.conversation_id,
      from: senderLabel({
        fromName: email.from_name,
        name: sender.name,
        email: email.from?.[0] || sender.email,
      }),
      // The exact subject of this e-mail, not the one that opened the thread.
      subject:
        email.subject?.trim() ||
        data.conversation?.additional_attributes?.mail_subject?.trim() ||
        '(sem assunto)',
      document: documentIn(body),
      snippet:
        plainSnippet(body, 130) || plainSnippet(email.html_content?.full, 130),
    },
    ...toasts.value,
  ].slice(0, MAX);
  schedule(id);
};

const open = toast => {
  dismiss(toast.id);
  const accountId = store.getters.getCurrentAccountId;
  router.push({
    name: 'rotta_gmail',
    params: { accountId },
    query: { c: toast.conversationId },
  });
};

onMounted(() => emitter.on('rotta:following-message', onMessage));
onBeforeUnmount(() => {
  emitter.off('rotta:following-message', onMessage);
  timers.forEach(clearTimeout);
});
</script>

<template>
  <div class="rmt" aria-live="polite">
    <TransitionGroup name="rmt">
      <div
        v-for="toast in toasts"
        :key="toast.id"
        class="rmt-card"
        role="button"
        tabindex="0"
        @click="open(toast)"
        @keydown.enter="open(toast)"
        @mouseenter="pause(toast.id)"
        @mouseleave="schedule(toast.id)"
      >
        <span class="rmt-app">
          <span class="rotta-icon-gmail rmt-logo" aria-hidden="true" />
        </span>
        <div class="rmt-body">
          <div class="rmt-head">
            <span class="rmt-from">{{ toast.from }}</span>
            <span class="rmt-time">agora</span>
          </div>
          <p class="rmt-title">{{ toast.subject }}</p>
          <p v-if="toast.document" class="rmt-doc">
            <span class="i-lucide-file-text size-3.5" aria-hidden="true" />
            <span>{{ toast.document }}</span>
          </p>
          <p v-else-if="toast.snippet" class="rmt-snippet">
            {{ toast.snippet }}
          </p>
        </div>
        <button
          type="button"
          class="rmt-close"
          title="Fechar"
          @click.stop="dismiss(toast.id)"
        >
          <span class="i-lucide-x size-3" aria-hidden="true" />
        </button>
      </div>
    </TransitionGroup>
  </div>
</template>

<style scoped>
.rmt {
  position: fixed;
  right: 18px;
  bottom: 18px;
  z-index: 10000;
  display: flex;
  flex-direction: column-reverse;
  gap: 10px;
  width: min(360px, calc(100vw - 24px));
  pointer-events: none;
}

.rmt-card {
  position: relative;
  display: flex;
  gap: 12px;
  align-items: flex-start;
  padding: 12px 14px;
  border-radius: 18px;
  background: rgb(246 246 248 / 0.78);
  backdrop-filter: blur(28px) saturate(180%);
  -webkit-backdrop-filter: blur(28px) saturate(180%);
  border: 1px solid rgb(255 255 255 / 0.55);
  box-shadow:
    0 0 0 0.5px rgb(0 0 0 / 0.08),
    0 12px 32px -8px rgb(0 0 0 / 0.28);
  color: #1d1d1f;
  font-family: -apple-system, BlinkMacSystemFont, 'SF Pro Text', 'Inter',
    'Segoe UI', sans-serif;
  cursor: pointer;
  pointer-events: auto;
  transition: transform 160ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rmt-card:active {
  transform: scale(0.98);
}

.rmt-app {
  display: grid;
  flex: none;
  place-items: center;
  width: 38px;
  height: 38px;
  border-radius: 10px;
  background: #fff;
  box-shadow: 0 1px 2px rgb(0 0 0 / 0.12);
}

.rmt-logo {
  font-size: 22px;
}

.rmt-body {
  flex: 1;
  min-width: 0;
}

.rmt-head {
  display: flex;
  gap: 8px;
  align-items: baseline;
  justify-content: space-between;
}

.rmt-from {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
  font-size: 12px;
  font-weight: 500;
  color: rgb(60 60 67 / 0.78);
}

.rmt-title {
  display: -webkit-box;
  margin: 1px 0 0;
  overflow: hidden;
  -webkit-line-clamp: 3;
  -webkit-box-orient: vertical;
  font-size: 13.5px;
  font-weight: 600;
  line-height: 1.3;
  overflow-wrap: anywhere;
}

.rmt-time {
  flex: none;
  font-size: 11px;
  color: rgb(60 60 67 / 0.6);
}

.rmt-doc {
  display: flex;
  gap: 5px;
  align-items: center;
  width: fit-content;
  max-width: 100%;
  padding: 3px 9px;
  margin: 6px 0 0;
  font-size: 12px;
  font-weight: 500;
  color: var(--rotta-accent-ink, #7a4022);
  background: rgb(var(--rotta-accent-rgb, 186 107 66) / 0.15);
  border-radius: 999px;
}

.rmt-doc > span:last-child {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.rmt-snippet {
  display: -webkit-box;
  margin: 2px 0 0;
  overflow: hidden;
  -webkit-line-clamp: 2;
  -webkit-box-orient: vertical;
  font-size: 12.5px;
  line-height: 1.35;
  color: rgb(60 60 67 / 0.78);
}

.rmt-close {
  position: absolute;
  top: -7px;
  left: -7px;
  display: grid;
  place-items: center;
  width: 20px;
  height: 20px;
  border-radius: 50%;
  background: rgb(246 246 248 / 0.95);
  box-shadow:
    0 0 0 0.5px rgb(0 0 0 / 0.15),
    0 2px 6px rgb(0 0 0 / 0.15);
  color: #3a3a3c;
  opacity: 0;
  transition: opacity 120ms ease;
}

.rmt-card:hover .rmt-close,
.rmt-card:focus-visible .rmt-close {
  opacity: 1;
}

.dark .rmt-card {
  background: rgb(40 40 44 / 0.78);
  border-color: rgb(255 255 255 / 0.1);
  color: #f5f5f7;
}

.dark .rmt-doc {
  color: var(--rotta-accent-ink, #eab998);
}

.dark .rmt-from,
.dark .rmt-time,
.dark .rmt-snippet {
  color: rgb(235 235 245 / 0.6);
}

.dark .rmt-close {
  background: rgb(58 58 60 / 0.95);
  color: #f5f5f7;
}

.rmt-enter-active {
  transition:
    transform 420ms cubic-bezier(0.32, 0.72, 0, 1),
    opacity 300ms ease;
}

.rmt-leave-active {
  transition:
    transform 220ms ease-in,
    opacity 200ms ease;
}

.rmt-enter-from,
.rmt-leave-to {
  opacity: 0;
  transform: translateX(110%);
}

@media (prefers-reduced-motion: reduce) {
  .rmt-enter-active,
  .rmt-leave-active {
    transition: opacity 200ms ease;
  }

  .rmt-enter-from,
  .rmt-leave-to {
    transform: none;
  }
}
</style>
