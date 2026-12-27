<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* global axios */
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { useRoute, useRouter } from 'vue-router';
import { useStore } from 'vuex';
import { emitter } from 'shared/helpers/mitt';
import { Letter } from 'vue-letter';
import { allowedCssProperties } from 'lettersanitizer';
import { useAccount } from 'dashboard/composables/useAccount';
import { useMapGetter } from 'dashboard/composables/store.js';
import { useAlert } from 'dashboard/composables';
import {
  fullDate,
  gmailDate,
  initialsOf,
  isEmailInbox,
  messageBody,
  messageFrom,
  plainSnippet,
  replySubject,
  splitEmails,
  threadDocument,
  threadMessages,
  threadSender,
  threadSnippet,
  threadSubject,
} from './gmailHelpers';

// Sidebar "Gmail": the Rotta Gmail, read and answered inside the chat. The
// mailbox is the chat's e-mail inbox (Gmail connected by Google sign-in);
// each e-mail thread is a conversation.
const FOLDERS = [
  { key: 'open', label: 'Caixa de entrada', icon: 'i-lucide-inbox' },
  { key: 'resolved', label: 'Arquivados', icon: 'i-lucide-archive' },
  { key: 'all', label: 'Todos os e-mails', icon: 'i-lucide-mails' },
];
const LETTER_CSS = [...allowedCssProperties, 'transform', 'transform-origin'];

const router = useRouter();
const store = useStore();
const route = useRoute();
const { accountId } = useAccount();
const inboxes = useMapGetter('inboxes/getInboxes');
const mailbox = computed(() => (inboxes.value || []).find(isEmailInbox));
// The inbox list is only fetched by other screens: when Gmail is the first
// page opened, fetch it here, and say "loading" instead of "connect".
const inboxesReady = ref((inboxes.value || []).length > 0);

const folder = ref('open');
const threads = ref([]);
const loadingList = ref(false);
const listError = ref(false);
const search = ref('');
const selected = ref(null);
const messages = ref([]);
const loadingThread = ref(false);

// Composer: reply, reply to all, forward, or a new e-mail.
const composer = ref(null);
const sending = ref(false);
const fileInput = ref(null);

const base = computed(() => `/api/v1/accounts/${accountId.value}`);

const visibleThreads = computed(() => {
  const term = search.value.trim().toLowerCase();
  if (!term) return threads.value;
  return threads.value.filter(thread =>
    [
      threadSubject(thread),
      threadSender(thread).name,
      threadSender(thread).email,
      threadSnippet(thread),
    ]
      .join(' ')
      .toLowerCase()
      .includes(term)
  );
});

const unreadCount = computed(
  () => threads.value.filter(thread => thread.unread_count > 0).length
);

const loadThreads = async ({ quiet = false } = {}) => {
  if (!mailbox.value) return;
  if (!quiet) loadingList.value = true;
  listError.value = false;
  try {
    const all = [];
    for (let page = 1; page <= 4; page += 1) {
      // eslint-disable-next-line no-await-in-loop
      const { data } = await axios.get(`${base.value}/conversations`, {
        params: {
          inbox_id: mailbox.value.id,
          status: folder.value,
          page,
          sort_by: 'last_activity_at_desc',
        },
      });
      const payload = data?.data?.payload || [];
      all.push(...payload);
      if (payload.length < 25) break;
    }
    threads.value = all;
    // Hoisted function declaration further down.
    // eslint-disable-next-line no-use-before-define
    openFromRoute();
  } catch {
    listError.value = true;
  } finally {
    loadingList.value = false;
  }
};

const loadMessages = async thread => {
  loadingThread.value = true;
  messages.value = [];
  try {
    let collected = [];
    let before = null;
    for (let i = 0; i < 5; i += 1) {
      // eslint-disable-next-line no-await-in-loop
      const { data } = await axios.get(
        `${base.value}/conversations/${thread.id}/messages`,
        { params: before ? { before } : {} }
      );
      const payload = data?.payload || [];
      collected = payload.concat(collected);
      if (payload.length < 20) break;
      before = payload[0].id;
    }
    if (selected.value?.id === thread.id) {
      messages.value = threadMessages(collected);
    }
  } catch {
    useAlert('Não foi possível abrir este e-mail.');
  } finally {
    loadingThread.value = false;
  }
};

const openThread = thread => {
  selected.value = thread;
  composer.value = null;
  loadMessages(thread);
  if (thread.unread_count > 0) {
    axios
      .post(`${base.value}/conversations/${thread.id}/update_last_seen`)
      .catch(() => {});
    thread.unread_count = 0;
  }
};

const closeThread = () => {
  selected.value = null;
  messages.value = [];
  composer.value = null;
};

const subject = computed(() =>
  selected.value ? threadSubject(selected.value) : ''
);

const expanded = ref(new Set());
watch(messages, list => {
  expanded.value = new Set(list.length ? [list[list.length - 1].id] : []);
});
const toggleExpand = id => {
  const next = new Set(expanded.value);
  if (next.has(id)) next.delete(id);
  else next.add(id);
  expanded.value = next;
};

const startReply = mode => {
  const sender = threadSender(selected.value);
  const own = (mailbox.value?.email || '').toLowerCase();
  const cc =
    mode === 'all'
      ? [
          ...new Set(
            messages.value
              .filter(message => message.message_type === 0)
              .flatMap(message => {
                const email = message.content_attributes?.email || {};
                return [...(email.to || []), ...(email.cc || [])];
              })
              .map(address => String(address).toLowerCase())
              .filter(address => address && address !== own)
              .filter(address => address !== sender.email.toLowerCase())
          ),
        ]
      : [];
  composer.value = {
    mode,
    to: mode === 'forward' ? '' : sender.email,
    cc: cc.join(', '),
    subject:
      mode === 'forward'
        ? replySubject(subject.value, 'Enc')
        : replySubject(subject.value, 'Re'),
    body: '',
    files: [],
  };
};

const startNew = () => {
  selected.value = null;
  messages.value = [];
  composer.value = {
    mode: 'new',
    to: '',
    cc: '',
    subject: '',
    body: '',
    files: [],
  };
};

const forwardedText = () => {
  const last = messages.value[messages.value.length - 1];
  if (!last) return '';
  const from = messageFrom(last, selected.value);
  const { text } = messageBody(last);
  return `\n\n---------- Mensagem encaminhada ----------\nDe: ${from.name} ${from.email ? `<${from.email}>` : ''}\nData: ${fullDate(last.created_at)}\nAssunto: ${subject.value}\n\n${text}`;
};

const pickFiles = event => {
  composer.value.files = [
    ...composer.value.files,
    ...Array.from(event.target.files || []),
  ];
  event.target.value = '';
};
const removeFile = index => composer.value.files.splice(index, 1);

const findOrCreateContact = async email => {
  const { data } = await axios.get(`${base.value}/contacts/search`, {
    params: { q: email },
  });
  const found = (data?.payload || []).find(
    contact => (contact.email || '').toLowerCase() === email.toLowerCase()
  );
  if (found) return found.id;
  const created = await axios.post(`${base.value}/contacts`, {
    name: email.split('@')[0],
    email,
  });
  return created.data?.payload?.contact?.id || created.data?.payload?.id;
};

const sendNewThread = async ({ to, cc, subjectText, body, files }) => {
  const [first, ...others] = to;
  const contactId = await findOrCreateContact(first);
  const { data } = await axios.post(`${base.value}/conversations`, {
    inbox_id: mailbox.value.id,
    contact_id: contactId,
    status: 'open',
    additional_attributes: { mail_subject: subjectText },
  });
  const conversationId = data?.id;
  const payload = new FormData();
  payload.append('content', body);
  payload.append('private', false);
  payload.append('cc_emails', [...others, ...cc].join(','));
  payload.append('bcc_emails', '');
  files.forEach(file => payload.append('attachments[]', file));
  await axios.post(
    `${base.value}/conversations/${conversationId}/messages`,
    payload
  );
};

const send = async () => {
  const draft = composer.value;
  if (!draft || sending.value) return;
  const to = splitEmails(draft.to);
  const cc = splitEmails(draft.cc);
  const body =
    draft.mode === 'forward'
      ? `${draft.body}${forwardedText()}`
      : draft.body.trim();
  if (!body.trim()) {
    useAlert('Escreva a mensagem antes de enviar.');
    return;
  }
  if (['forward', 'new'].includes(draft.mode) && !to.length) {
    useAlert('Coloque pelo menos um destinatário válido.');
    return;
  }
  sending.value = true;
  try {
    if (draft.mode === 'reply' || draft.mode === 'all') {
      const payload = new FormData();
      payload.append('content', body);
      payload.append('private', false);
      payload.append('cc_emails', cc.join(','));
      payload.append('bcc_emails', '');
      draft.files.forEach(file => payload.append('attachments[]', file));
      await axios.post(
        `${base.value}/conversations/${selected.value.id}/messages`,
        payload
      );
      composer.value = null;
      await loadMessages(selected.value);
    } else {
      await sendNewThread({
        to,
        cc,
        subjectText: draft.subject || '(sem assunto)',
        body,
        files: draft.files,
      });
      composer.value = null;
      if (folder.value !== 'open') folder.value = 'open';
      else loadThreads({ quiet: true });
    }
    useAlert('E-mail enviado.');
  } catch {
    useAlert('O e-mail não foi enviado. Confira os endereços e tente de novo.');
  } finally {
    sending.value = false;
  }
};

const setStatus = async status => {
  const thread = selected.value;
  if (!thread) return;
  try {
    await axios.post(`${base.value}/conversations/${thread.id}/toggle_status`, {
      status,
    });
    threads.value = threads.value.filter(item => item.id !== thread.id);
    closeThread();
    useAlert(
      status === 'resolved' ? 'Arquivado.' : 'Movido para a caixa de entrada.'
    );
  } catch {
    useAlert('Não foi possível mudar este e-mail agora.');
  }
};

const markUnread = async () => {
  const thread = selected.value;
  if (!thread) return;
  try {
    await axios.post(`${base.value}/conversations/${thread.id}/unread`);
    thread.unread_count = 1;
    closeThread();
  } catch {
    useAlert('Não foi possível marcar como não lido.');
  }
};

const openInChat = () => {
  if (!selected.value) return;
  router.push(
    `/app/accounts/${accountId.value}/conversations/${selected.value.id}`
  );
};

const connectGmail = () =>
  router.push(`/app/accounts/${accountId.value}/settings/inboxes/new/email`);

watch(folder, () => {
  closeThread();
  loadThreads();
});
watch(mailbox, (value, old) => {
  if (value && !old) loadThreads();
});

let refreshTimer = null;
// Opened from the "new e-mail" notification: /gmail?c=<conversation id>.
function openFromRoute() {
  const id = Number(route.query.c);
  if (!id) return;
  const thread = threads.value.find(item => item.id === id);
  if (!thread) return;
  router.replace({ query: {} });
  openThread(thread);
}

watch(
  () => route.query.c,
  value => {
    if (value) openFromRoute();
  }
);

// A new e-mail arrived: refresh the list right away instead of waiting.
const onIncoming = data => {
  if (data?.inbox_id && data.inbox_id === mailbox.value?.id) {
    loadThreads({ quiet: true });
  }
};

watch(mailbox, (value, previous) => {
  if (value && !previous) loadThreads();
});

onMounted(async () => {
  if (!inboxesReady.value) {
    try {
      await store.dispatch('inboxes/get');
    } finally {
      inboxesReady.value = true;
    }
  }
  loadThreads();
  refreshTimer = setInterval(() => loadThreads({ quiet: true }), 60000);
  emitter.on('rotta:following-message', onIncoming);
});
onBeforeUnmount(() => {
  clearInterval(refreshTimer);
  emitter.off('rotta:following-message', onIncoming);
});
</script>

<template>
  <section class="gm">
    <header class="gm-top">
      <div class="gm-brand">
        <span class="rotta-icon-gmail gm-logo" aria-hidden="true" />
        <span class="gm-brand-name">Gmail</span>
      </div>
      <label class="gm-search">
        <span class="i-lucide-search size-5" aria-hidden="true" />
        <input
          v-model="search"
          type="search"
          placeholder="Pesquisar e-mail"
          aria-label="Pesquisar e-mail"
        />
      </label>
      <p
        v-if="mailbox"
        class="gm-account"
        :title="mailbox.email || mailbox.name"
      >
        {{ mailbox.email || mailbox.name }}
      </p>
    </header>

    <div v-if="!mailbox && !inboxesReady" class="gm-card gm-empty">
      <p>Carregando e-mails…</p>
    </div>

    <div v-else-if="!mailbox" class="gm-card gm-empty">
      <span class="rotta-icon-gmail gm-empty-logo" aria-hidden="true" />
      <h2>Conecte o Gmail da Rotta</h2>
      <p>
        Entre com a conta do Google da Rotta uma vez. Os e-mails passam a chegar
        aqui, e as respostas saem pelo próprio Gmail.
      </p>
      <button type="button" class="gm-compose" @click="connectGmail">
        Conectar o Gmail
      </button>
    </div>

    <div v-else class="gm-body">
      <nav class="gm-nav" aria-label="Pastas">
        <button type="button" class="gm-compose" @click="startNew">
          <span class="i-lucide-pencil size-5" aria-hidden="true" />
          Escrever
        </button>
        <button
          v-for="item in FOLDERS"
          :key="item.key"
          type="button"
          class="gm-folder"
          :class="{ 'is-active': folder === item.key }"
          @click="folder = item.key"
        >
          <span :class="item.icon" class="size-5" aria-hidden="true" />
          <span class="gm-folder-label">{{ item.label }}</span>
          <span
            v-if="item.key === 'open' && folder === 'open' && unreadCount"
            class="gm-folder-count"
          >
            {{ unreadCount }}
          </span>
        </button>
      </nav>

      <main class="gm-card">
        <!-- Lista (como a caixa de entrada do Gmail) -->
        <template v-if="!selected && !composer">
          <div class="gm-toolbar">
            <button
              type="button"
              class="gm-icon-btn"
              title="Atualizar"
              :disabled="loadingList"
              @click="loadThreads()"
            >
              <span
                class="i-lucide-rotate-cw size-[18px]"
                :class="{ 'animate-spin': loadingList }"
                aria-hidden="true"
              />
            </button>
            <span class="flex-1" />
            <span class="gm-range">
              {{ visibleThreads.length ? `1–${visibleThreads.length}` : '0' }}
            </span>
          </div>
          <div class="gm-list">
            <p v-if="loadingList && !threads.length" class="gm-hint">
              Carregando e-mails…
            </p>
            <p v-else-if="listError" class="gm-hint">
              Não foi possível carregar os e-mails.
              <button type="button" class="underline" @click="loadThreads()">
                Tentar de novo
              </button>
            </p>
            <p v-else-if="!visibleThreads.length" class="gm-hint">
              {{
                search
                  ? 'Nenhum e-mail encontrado.'
                  : 'Nenhum e-mail nesta pasta.'
              }}
            </p>
            <button
              v-for="thread in visibleThreads"
              :key="thread.id"
              type="button"
              class="gm-row"
              :class="{ 'is-unread': thread.unread_count > 0 }"
              @click="openThread(thread)"
            >
              <span class="gm-row-from">{{ threadSender(thread).name }}</span>
              <span class="gm-row-text">
                <span class="gm-row-subject">{{ threadSubject(thread) }}</span>
                <span v-if="threadDocument(thread)" class="gm-row-doc">
                  <span
                    class="i-lucide-file-text size-3 shrink-0"
                    aria-hidden="true"
                  />
                  {{ threadDocument(thread) }}
                </span>
                <span v-if="threadSnippet(thread)" class="gm-row-snippet">
                  - {{ threadSnippet(thread) }}
                </span>
              </span>
              <span class="gm-row-date">{{
                gmailDate(thread.last_activity_at)
              }}</span>
            </button>
          </div>
        </template>

        <!-- Conversa aberta -->
        <template v-if="selected">
          <div class="gm-toolbar">
            <button
              type="button"
              class="gm-icon-btn"
              title="Voltar"
              @click="closeThread"
            >
              <span
                class="i-lucide-arrow-left size-[18px]"
                aria-hidden="true"
              />
            </button>
            <button
              v-if="folder !== 'resolved'"
              type="button"
              class="gm-icon-btn"
              title="Arquivar"
              @click="setStatus('resolved')"
            >
              <span class="i-lucide-archive size-[18px]" aria-hidden="true" />
            </button>
            <button
              v-else
              type="button"
              class="gm-icon-btn"
              title="Mover para a caixa de entrada"
              @click="setStatus('open')"
            >
              <span class="i-lucide-inbox size-[18px]" aria-hidden="true" />
            </button>
            <button
              type="button"
              class="gm-icon-btn"
              title="Marcar como não lido"
              @click="markUnread"
            >
              <span class="i-lucide-mail size-[18px]" aria-hidden="true" />
            </button>
            <button
              type="button"
              class="gm-icon-btn"
              title="Abrir no chat"
              @click="openInChat"
            >
              <span
                class="i-lucide-message-square size-[18px]"
                aria-hidden="true"
              />
            </button>
          </div>
          <div class="gm-thread">
            <h1 class="gm-subject">{{ subject }}</h1>
            <p v-if="loadingThread" class="gm-hint">Abrindo…</p>
            <div
              v-for="message in messages"
              :key="message.id"
              class="gm-msg"
              :class="{ 'is-collapsed': !expanded.has(message.id) }"
            >
              <button
                type="button"
                class="gm-msg-head"
                @click="toggleExpand(message.id)"
              >
                <span class="gm-avatar" aria-hidden="true">
                  {{ initialsOf(messageFrom(message, selected).name) }}
                </span>
                <span class="gm-msg-who">
                  <span class="gm-msg-line">
                    <strong>{{ messageFrom(message, selected).name }}</strong>
                    <span
                      v-if="messageFrom(message, selected).email"
                      class="gm-muted"
                    >
                      &lt;{{ messageFrom(message, selected).email }}&gt;
                    </span>
                  </span>
                  <span
                    v-if="!expanded.has(message.id)"
                    class="gm-muted gm-ellipsis"
                  >
                    {{
                      plainSnippet(
                        messageBody(message).html || messageBody(message).text,
                        120
                      )
                    }}
                  </span>
                  <span v-else class="gm-muted">para mim</span>
                </span>
                <span class="gm-muted gm-msg-date">{{
                  fullDate(message.created_at)
                }}</span>
              </button>
              <div v-if="expanded.has(message.id)" class="gm-msg-body">
                <Letter
                  v-if="messageBody(message).html"
                  class-name="prose prose-bubble !max-w-none letter-render"
                  :html="messageBody(message).html"
                  :allowed-css-properties="LETTER_CSS"
                />
                <p v-else class="whitespace-pre-wrap">
                  {{ messageBody(message).text }}
                </p>
                <div v-if="message.attachments?.length" class="gm-files">
                  <a
                    v-for="file in message.attachments"
                    :key="file.id"
                    :href="file.data_url"
                    target="_blank"
                    rel="noopener noreferrer"
                    class="gm-file"
                  >
                    <span
                      class="i-lucide-paperclip size-3.5"
                      aria-hidden="true"
                    />
                    {{
                      (file.data_url || '').split('/').pop().split('?')[0] ||
                      'Anexo'
                    }}
                  </a>
                </div>
              </div>
            </div>
            <div v-if="!composer && messages.length" class="gm-actions">
              <button
                type="button"
                class="gm-pill"
                @click="startReply('reply')"
              >
                <span class="i-lucide-reply size-[18px]" aria-hidden="true" />
                Responder
              </button>
              <button type="button" class="gm-pill" @click="startReply('all')">
                <span
                  class="i-lucide-reply-all size-[18px]"
                  aria-hidden="true"
                />
                Responder a todos
              </button>
              <button
                type="button"
                class="gm-pill"
                @click="startReply('forward')"
              >
                <span class="i-lucide-forward size-[18px]" aria-hidden="true" />
                Encaminhar
              </button>
            </div>
          </div>
        </template>

        <form v-if="composer" class="gm-composer" @submit.prevent="send">
          <div class="gm-composer-title">
            <span>
              {{
                {
                  reply: 'Responder',
                  all: 'Responder a todos',
                  forward: 'Encaminhar',
                  new: 'Nova mensagem',
                }[composer.mode]
              }}
            </span>
            <button
              type="button"
              class="gm-icon-btn gm-icon-btn--sm"
              title="Fechar"
              @click="composer = null"
            >
              <span class="i-lucide-x size-4" aria-hidden="true" />
            </button>
          </div>
          <label class="gm-field">
            <span>Para</span>
            <input
              v-model="composer.to"
              type="text"
              :readonly="composer.mode === 'reply' || composer.mode === 'all'"
              placeholder="Destinatários"
            />
          </label>
          <label class="gm-field">
            <span>Cc</span>
            <input v-model="composer.cc" type="text" />
          </label>
          <label
            v-if="composer.mode === 'new' || composer.mode === 'forward'"
            class="gm-field"
          >
            <input
              v-model="composer.subject"
              type="text"
              placeholder="Assunto"
            />
          </label>
          <textarea v-model="composer.body" class="gm-textarea" rows="10" />
          <div v-if="composer.files.length" class="gm-files gm-files--compose">
            <span
              v-for="(file, index) in composer.files"
              :key="index"
              class="gm-file"
            >
              <span class="i-lucide-paperclip size-3.5" aria-hidden="true" />
              {{ file.name }}
              <button type="button" title="Remover" @click="removeFile(index)">
                <span class="i-lucide-x size-3" aria-hidden="true" />
              </button>
            </span>
          </div>
          <div class="gm-composer-bar">
            <button type="submit" class="gm-send" :disabled="sending">
              {{ sending ? 'Enviando…' : 'Enviar' }}
            </button>
            <button
              type="button"
              class="gm-icon-btn"
              title="Anexar arquivos"
              @click="fileInput.click()"
            >
              <span class="i-lucide-paperclip size-[18px]" aria-hidden="true" />
            </button>
            <input
              ref="fileInput"
              type="file"
              multiple
              hidden
              @change="pickFiles"
            />
            <span class="flex-1" />
            <button
              type="button"
              class="gm-icon-btn"
              title="Descartar rascunho"
              @click="composer = null"
            >
              <span class="i-lucide-trash-2 size-[18px]" aria-hidden="true" />
            </button>
          </div>
        </form>
      </main>
    </div>
  </section>
</template>

<style scoped>
/* Medidas e cores lidas do Gmail (dez/2026), com a fonte do sistema como
   reserva quando a Google Sans não está instalada. */
.gm {
  --gm-bg: #f8fafd;
  --gm-card: #fff;
  --gm-text: #202124;
  --gm-text-strong: #1f1f1f;
  --gm-muted: #5f6368;
  --gm-read: #f2f6fc;
  --gm-active: #d3e3fd;
  --gm-compose: #c2e7ff;
  --gm-compose-text: #001d35;
  --gm-search: #e9eef6;
  --gm-hover: rgb(68 71 70 / 0.08);
  --gm-line: rgb(100 121 143 / 0.12);
  --gm-blue: #0b57d0;
  display: flex;
  flex-direction: column;
  width: 100%;
  height: 100%;
  min-width: 0;
  background: var(--gm-bg);
  color: var(--gm-text);
  font-family:
    'Google Sans',
    Roboto,
    -apple-system,
    BlinkMacSystemFont,
    'SF Pro Text',
    'Segoe UI',
    Helvetica,
    Arial,
    sans-serif;
}

.gm-top {
  display: flex;
  align-items: center;
  gap: 8px;
  height: 64px;
  padding: 8px 16px 8px 20px;
}

.gm-brand {
  display: flex;
  align-items: center;
  gap: 10px;
  width: 236px;
  flex: none;
}

.gm-logo {
  font-size: 26px;
}

.gm-brand-name {
  font-size: 22px;
  color: var(--gm-muted);
  letter-spacing: 0;
}

.gm-search {
  display: flex;
  align-items: center;
  gap: 14px;
  flex: 1;
  max-width: 720px;
  height: 48px;
  padding: 0 18px;
  border-radius: 24px;
  background: var(--gm-search);
  color: #444746;
  transition:
    background 150ms ease,
    box-shadow 150ms ease;
}

.gm-search:focus-within {
  background: #fff;
  box-shadow:
    0 1px 1px 0 rgb(65 69 73 / 0.3),
    0 1px 3px 1px rgb(65 69 73 / 0.15);
}

.gm .gm-search input,
.gm .gm-field input,
.gm .gm-textarea {
  flex: 1;
  height: auto !important;
  margin: 0 !important;
  border: 0 !important;
  border-radius: 0 !important;
  box-shadow: none !important;
  outline: none !important;
  background: transparent !important;
  color: var(--gm-text-strong);
  appearance: none;
}

.gm .gm-search input {
  padding: 0 !important;
  font-size: 16px;
}

.gm-account {
  max-width: 240px;
  margin-left: auto;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
  font-size: 13px;
  color: var(--gm-muted);
}

.gm-body {
  display: flex;
  flex: 1;
  min-height: 0;
}

.gm-nav {
  display: flex;
  flex-direction: column;
  width: 256px;
  flex: none;
  padding-right: 16px;
  overflow-y: auto;
}

.gm-compose {
  display: inline-flex;
  align-items: center;
  gap: 12px;
  align-self: flex-start;
  height: 56px;
  margin: 8px 0 16px 8px;
  padding: 0 24px 0 18px;
  border-radius: 16px;
  background: var(--gm-compose);
  color: var(--gm-compose-text);
  font-size: 14px;
  font-weight: 500;
  transition: box-shadow 150ms ease;
}

.gm-compose:hover {
  box-shadow:
    0 1px 2px 0 rgb(60 64 67 / 0.3),
    0 1px 3px 1px rgb(60 64 67 / 0.15);
}

.gm-folder {
  display: flex;
  align-items: center;
  gap: 18px;
  height: 32px;
  padding: 0 12px 0 26px;
  border-radius: 0 16px 16px 0;
  font-size: 14px;
  color: var(--gm-text);
  text-align: left;
}

.gm-folder:hover {
  background: var(--gm-hover);
}

.gm-folder.is-active {
  background: var(--gm-active);
  font-weight: 700;
}

.gm-folder-label {
  flex: 1;
}

.gm-folder-count {
  font-size: 12px;
  font-weight: 700;
}

.gm-card {
  display: flex;
  flex-direction: column;
  flex: 1;
  min-width: 0;
  margin: 0 16px 16px 0;
  border-radius: 16px;
  background: var(--gm-card);
  overflow: hidden;
}

.gm-toolbar {
  display: flex;
  align-items: center;
  gap: 4px;
  height: 48px;
  padding: 0 16px;
  flex: none;
}

.gm-range {
  font-size: 12px;
  color: var(--gm-muted);
}

.gm-icon-btn {
  display: grid;
  place-items: center;
  width: 40px;
  height: 40px;
  border-radius: 50%;
  color: #444746;
}

.gm-icon-btn--sm {
  width: 28px;
  height: 28px;
}

.gm-icon-btn:hover:not(:disabled) {
  background: var(--gm-hover);
}

.gm-list {
  flex: 1;
  overflow-y: auto;
}

.gm-row {
  display: flex;
  align-items: center;
  width: 100%;
  height: 40px;
  padding: 0 16px 0 24px;
  gap: 12px;
  border-bottom: 1px solid var(--gm-line);
  background: var(--gm-read);
  font-size: 14px;
  text-align: left;
  cursor: pointer;
}

.gm-row.is-unread {
  background: var(--gm-card);
}

.gm-row:hover {
  position: relative;
  z-index: 1;
  box-shadow:
    inset 1px 0 0 #dadce0,
    inset -1px 0 0 #dadce0,
    0 1px 2px 0 rgb(60 64 67 / 0.3),
    0 1px 3px 1px rgb(60 64 67 / 0.15);
}

.gm-row-from {
  width: 200px;
  flex: none;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
  color: var(--gm-text);
}

.gm-row-text {
  flex: 1;
  min-width: 0;
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.gm-row-doc {
  display: inline-flex;
  gap: 4px;
  align-items: center;
  max-width: 22rem;
  padding: 1px 8px;
  margin-inline-start: 8px;
  overflow: hidden;
  font-size: 12px;
  text-overflow: ellipsis;
  white-space: nowrap;
  vertical-align: middle;
  background: rgb(var(--rotta-accent-rgb, 186 107 66) / 0.13);
  border-radius: 999px;
}

.gm-row-subject {
  color: var(--gm-text);
}

.gm-row-snippet {
  color: var(--gm-muted);
}

.gm-row-date {
  flex: none;
  width: 72px;
  text-align: right;
  font-size: 12px;
  color: var(--gm-muted);
}

.gm-row.is-unread .gm-row-from,
.gm-row.is-unread .gm-row-subject,
.gm-row.is-unread .gm-row-date {
  font-weight: 700;
  color: var(--gm-text-strong);
}

.gm-hint {
  padding: 24px;
  font-size: 14px;
  color: var(--gm-muted);
}

.gm-thread {
  flex: 1;
  overflow-y: auto;
  padding: 4px 24px 32px 72px;
}

.gm-subject {
  margin: 8px 0 20px;
  font-size: 22px;
  font-weight: 400;
  line-height: 28px;
  color: var(--gm-text-strong);
}

.gm-msg {
  position: relative;
  padding: 12px 0;
  border-bottom: 1px solid var(--gm-line);
}

.gm-msg-head {
  display: flex;
  width: 100%;
  align-items: flex-start;
  gap: 12px;
  margin-left: -56px;
  width: calc(100% + 56px);
  text-align: left;
}

.gm-avatar {
  display: grid;
  flex: none;
  place-items: center;
  width: 40px;
  height: 40px;
  border-radius: 50%;
  background: #1a73e8;
  color: #fff;
  font-size: 15px;
  font-weight: 500;
}

.gm-msg-who {
  display: flex;
  flex: 1;
  min-width: 0;
  flex-direction: column;
  gap: 2px;
  font-size: 14px;
}

.gm-msg-line {
  display: flex;
  gap: 6px;
  align-items: baseline;
}

.gm-msg-line strong {
  font-weight: 700;
  color: var(--gm-text-strong);
}

.gm-muted {
  font-size: 12px;
  color: var(--gm-muted);
}

.gm-ellipsis {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
  font-size: 14px;
}

.gm-msg-date {
  flex: none;
  padding-top: 2px;
}

.gm-msg-body {
  padding: 16px 0 4px;
  font-size: 14px;
  line-height: 20px;
  color: #222;
  overflow-x: auto;
}

.gm-files {
  display: flex;
  flex-wrap: wrap;
  gap: 8px;
  margin-top: 16px;
}

.gm-files--compose {
  margin: 0;
  padding: 0 16px 8px;
}

.gm-file {
  display: inline-flex;
  align-items: center;
  gap: 6px;
  max-width: 240px;
  height: 32px;
  padding: 0 12px;
  border: 1px solid #dadce0;
  border-radius: 16px;
  font-size: 13px;
  color: var(--gm-text);
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.gm-actions {
  display: flex;
  flex-wrap: wrap;
  gap: 12px;
  padding: 24px 0 0;
}

.gm-pill {
  display: inline-flex;
  align-items: center;
  gap: 8px;
  height: 36px;
  padding: 0 24px 0 16px;
  border: 1px solid #747775;
  border-radius: 18px;
  font-size: 14px;
  font-weight: 500;
  color: #444746;
}

.gm-pill:hover {
  background: var(--gm-hover);
}

.gm-composer {
  display: flex;
  flex-direction: column;
  margin: 0 24px 24px 72px;
  border-radius: 16px;
  background: #fff;
  box-shadow:
    0 1px 2px 0 rgb(60 64 67 / 0.3),
    0 2px 6px 2px rgb(60 64 67 / 0.15);
  overflow: hidden;
}

.gm-composer-title {
  display: flex;
  align-items: center;
  justify-content: space-between;
  height: 40px;
  padding: 0 8px 0 16px;
  background: #f2f6fc;
  font-size: 14px;
  font-weight: 500;
  color: var(--gm-text-strong);
}

.gm-field {
  display: flex;
  align-items: center;
  gap: 8px;
  min-height: 40px;
  margin: 0 16px;
  border-bottom: 1px solid #f1f3f4;
  font-size: 14px;
  color: var(--gm-muted);
}

.gm .gm-field input {
  padding: 8px 0 !important;
  font-size: 14px;
}

.gm .gm-textarea {
  min-height: 220px;
  padding: 12px 16px !important;
  resize: vertical;
  font-size: 14px;
  line-height: 20px;
}

.gm-composer-bar {
  display: flex;
  align-items: center;
  gap: 4px;
  padding: 8px 12px 12px 16px;
}

.gm-send {
  height: 36px;
  padding: 0 24px;
  border-radius: 18px;
  background: var(--gm-blue);
  color: #fff;
  font-size: 14px;
  font-weight: 500;
}

.gm-send:hover:not(:disabled) {
  box-shadow:
    0 1px 2px 0 rgb(60 64 67 / 0.3),
    0 1px 3px 1px rgb(60 64 67 / 0.15);
}

.gm-send:disabled {
  opacity: 0.6;
}

.gm-empty {
  align-items: center;
  justify-content: center;
  gap: 12px;
  margin: 0 16px 16px;
  text-align: center;
  color: var(--gm-muted);
}

.gm-empty h2 {
  font-size: 22px;
  font-weight: 400;
  color: var(--gm-text-strong);
}

.gm-empty p {
  max-width: 440px;
  font-size: 14px;
}

.gm-empty .gm-compose {
  align-self: center;
  margin: 8px 0 0;
}

.gm-empty-logo {
  font-size: 64px;
}

.dark .gm {
  --gm-bg: #1b1b1b;
  --gm-card: #2d2e30;
  --gm-text: #e3e3e3;
  --gm-text-strong: #f1f1f1;
  --gm-muted: #a8abaf;
  --gm-read: #262729;
  --gm-active: #004a77;
  --gm-compose: #004a77;
  --gm-compose-text: #c2e7ff;
  --gm-search: #3c3d3f;
  --gm-hover: rgb(227 227 227 / 0.08);
  --gm-line: rgb(227 227 227 / 0.1);
  --gm-blue: #a8c7fa;
}

.dark .gm-send {
  color: #062e6f;
}

.dark .gm-composer,
.dark .gm-search:focus-within {
  background: #2d2e30;
}

.dark .gm-composer-title {
  background: #37393b;
}

.dark .gm-msg-body {
  color: #e3e3e3;
}

@media (max-width: 1000px) {
  .gm-nav {
    width: 72px;
    padding-right: 8px;
  }

  .gm-folder-label,
  .gm-folder-count,
  .gm-brand-name {
    display: none;
  }

  .gm-folder {
    justify-content: center;
    padding: 0;
    border-radius: 16px;
    margin: 0 8px;
  }

  .gm-compose {
    width: 56px;
    padding: 0;
    justify-content: center;
    font-size: 0;
  }

  .gm-brand {
    width: auto;
  }

  .gm-account {
    display: none;
  }
}

@media (max-width: 640px) {
  /* Phone: Escrever and the folders become one row above the list. */
  .gm-body {
    flex-direction: column;
  }

  .gm-nav {
    flex-direction: row;
    align-items: center;
    gap: 6px;
    width: auto;
    padding: 0 12px 8px;
    overflow-x: auto;
    overflow-y: hidden;
  }

  .gm-compose {
    width: auto;
    height: 40px;
    margin: 0 4px 0 0;
    padding: 0 16px 0 12px;
    font-size: 14px;
    flex: none;
  }

  .gm-folder {
    flex: none;
    height: 36px;
    margin: 0;
    padding: 0 12px;
    gap: 8px;
    border-radius: 18px;
  }

  .gm-folder-label {
    display: inline;
  }

  .gm-card {
    margin: 0;
    border-radius: 0;
  }

  /* Phone: two lines like the Gmail app (sender and date above, subject
     and preview below) instead of one line cut after a few words. */
  .gm-row {
    display: grid;
    grid-template-columns: minmax(0, 1fr) auto;
    grid-template-areas:
      'from date'
      'text text';
    align-content: center;
    gap: 2px 8px;
    height: auto;
    min-height: 64px;
    padding: 10px 14px;
  }

  .gm-row-from {
    grid-area: from;
    width: auto;
  }

  .gm-row-date {
    grid-area: date;
    width: auto;
  }

  .gm-row-text {
    grid-area: text;
    display: -webkit-box;
    -webkit-box-orient: vertical;
    -webkit-line-clamp: 2;
    font-size: 13px;
    line-height: 1.35;
    white-space: normal;
  }

  /* Room for the round menu button that floats over the bottom-left corner. */
  .gm-list {
    padding-bottom: 5.5rem;
  }

  .gm-thread {
    padding: 4px 14px 5.5rem;
  }

  .gm-msg-head {
    margin-left: 0;
    width: 100%;
  }

  .gm-composer {
    margin: 0 12px 16px;
  }

  .gm-msg-line .gm-muted {
    display: none;
  }

  .gm-msg-date {
    max-width: 92px;
    text-align: right;
  }
}
</style>
