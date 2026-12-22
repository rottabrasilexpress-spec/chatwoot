<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, nextTick, reactive, ref, watch } from 'vue';
import { useRoute } from 'vue-router';
import { useWindowSize } from '@vueuse/core';
import { useAlert } from 'dashboard/composables';
import { useMapGetter } from 'dashboard/composables/store';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { useRottaAi } from 'dashboard/composables/useRottaAi';
import useConversationAiBrief from 'dashboard/composables/useConversationAiBrief';
import ConversationAiBrief from 'dashboard/components-next/copilot/ConversationAiBrief.vue';
import RottaWindow from 'dashboard/components-next/RottaWindow/RottaWindow.vue';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { emitter } from 'shared/helpers/mitt';
import { INBOX_TYPES } from 'dashboard/helper/inbox';
import { openHubDoc } from 'dashboard/helper/hubDocWindow';
import { openPayments } from 'dashboard/helper/rottaPayments';
import { openRouteMap, routeFromProfile } from 'dashboard/helper/rottaRouteMap';
import {
  closeRottaAi,
  dockRottaAi,
  rottaAiWindow,
} from 'dashboard/helper/rottaAi';
import AiChat from './AiChat.vue';
import AiComposer from './AiComposer.vue';
import AiMemory from './AiMemory.vue';
import AiTabs from './AiTabs.vue';

// The Pergunte para IA: a floating window over the chat, or a panel beside it.
// It always talks about the conversation on screen.
const PHONE = 720;
// Below this the list and the conversation need the whole width.
const DOCKABLE = 1100;
const DOCS = {
  contrato: 'contract',
  inventario: 'inventory',
  ordem_servico: 'service_order',
};

const route = useRoute();
const { width } = useWindowSize();
const currentChat = useMapGetter('getSelectedChat');
const accountId = useMapGetter('getCurrentAccountId');
const user = useMapGetter('getCurrentUser');
const lastPublicMessage = useMapGetter('getLastEmailInSelectedChat');
const contactOf = useMapGetter('contacts/getContact');
const inboxOf = useMapGetter('inboxes/getInbox');

const { uiSettings, updateUISettings } = useUISettings();
// The inbox view shows a conversation without its number in the address.
const conversationId = computed(() => {
  const inAddress = route.params.conversation_id || route.params.conversationId;
  if (inAddress) return Number(inAddress);
  return route.name === 'inbox_view_conversation'
    ? Number(currentChat.value?.id) || null
    : null;
});
const chat = computed(() =>
  Number(currentChat.value?.id) === conversationId.value
    ? currentChat.value
    : {}
);
const contact = computed(() => {
  const sender = chat.value.meta?.sender || {};
  const stored = sender.id ? contactOf.value(sender.id) : null;
  return stored?.id ? stored : sender;
});
const clientName = computed(() => contact.value.name || '');

const isOpen = computed(() => rottaAiWindow.open);
const canDock = computed(() => width.value >= DOCKABLE);
const isDocked = computed(() => rottaAiWindow.docked && canDock.value);
const ai = useRottaAi({ conversationId, enabled: isOpen });

// The automatic review. In the floating window it waits in the pill instead
// of jumping over what the person is doing.
const briefUnseen = ref(false);
const { brief } = useConversationAiBrief({
  accountId,
  conversationId,
  chat: currentChat,
  user,
  lastPublicMessage,
  openPanel: () => {
    if (width.value < PHONE) return;
    if (rottaAiWindow.open) {
      briefUnseen.value = rottaAiWindow.view !== 'analysis';
      return;
    }
    Object.assign(rottaAiWindow, {
      open: true,
      minimized: !isDocked.value,
      view: 'analysis',
    });
    briefUnseen.value = !isDocked.value;
  },
});
const view = computed(() =>
  rottaAiWindow.view === 'analysis' && !brief.value
    ? 'chat'
    : rottaAiWindow.view
);
const show = name => {
  rottaAiWindow.view = name;
  if (name === 'analysis') briefUnseen.value = false;
};
const composer = ref(null);
const focusField = async () => {
  await nextTick();
  // The window takes the focus when it opens; the field comes after it.
  await new Promise(resolve => {
    window.requestAnimationFrame(resolve);
  });
  if (view.value === 'chat' && width.value >= PHONE) composer.value?.focus();
};
watch(
  () => rottaAiWindow.minimized,
  minimized => {
    if (minimized) return;
    if (view.value === 'analysis') briefUnseen.value = false;
    focusField();
  }
);

// Older versions kept this panel open in the account settings.
if (uiSettings.value?.is_conversation_ai_open)
  updateUISettings({
    is_copilot_panel_open: false,
    is_conversation_ai_open: false,
  });

const drafts = reactive({});
const draft = computed({
  get: () => drafts[conversationId.value] || '',
  set: value => {
    drafts[conversationId.value] = value;
  },
});
const deep = ref(false);
watch(() => rottaAiWindow.request, focusField, { immediate: true });
watch(conversationId, () => {
  deep.value = false;
  briefUnseen.value = false;
});

const ask = async ({ text, voiceSeconds = 0 }) => {
  show('chat');
  const typed = draft.value;
  if (!voiceSeconds && typed.trim() === text.trim()) draft.value = '';
  try {
    await ai.ask({ text, voiceSeconds, deep: deep.value });
  } catch (error) {
    draft.value = draft.value || text;
    useAlert(
      error?.response?.data?.message || 'Não consegui enviar a pergunta agora.'
    );
  }
};
const correct = async () => {
  if (!draft.value.trim()) draft.value = 'Não era isso. O certo é ';
  await focusField();
};

const useText = text => {
  const channel = inboxOf.value(chat.value.inbox_id)?.channel_type;
  emitter.emit(
    [INBOX_TYPES.WEB, INBOX_TYPES.EMAIL].includes(channel)
      ? BUS_EVENTS.INSERT_INTO_RICH_EDITOR
      : BUS_EVENTS.INSERT_INTO_NORMAL_EDITOR,
    text.body
  );
  useAlert('Texto no campo de mensagem. Confira e envie.');
  if (width.value < PHONE) rottaAiWindow.minimized = true;
};

const openWindow = name => {
  if (DOCS[name]) {
    openHubDoc({
      contact: contact.value,
      conversationId: conversationId.value,
      docKey: DOCS[name],
      closed: (chat.value.labels || []).includes('clientes-fechados'),
    });
  } else if (name === 'financeiro') {
    openPayments({
      contactId: contact.value.id,
      conversationId: conversationId.value,
    });
  } else if (name === 'mapa') {
    const profile = contact.value.custom_attributes?.rotta_move_profile;
    if (
      !openRouteMap({ ...routeFromProfile(profile), title: clientName.value })
    )
      useAlert('O perfil ainda não tem origem e destino.');
  } else {
    updateUISettings({ is_contact_sidebar_open: true });
  }
};

const PANEL_KEY = 'rotta-conversation-ai-width';
const panelWidth = ref(Number(window.localStorage.getItem(PANEL_KEY)) || 440);
const maxPanel = computed(() =>
  Math.max(340, Math.min(960, width.value - 640))
);
const resize = value => {
  panelWidth.value = Math.min(maxPanel.value, Math.max(340, value));
};
watch(maxPanel, () => resize(panelWidth.value), { immediate: true });
let drag = null;
const startResize = event => {
  if (event.button !== 0) return;
  drag = { x: event.clientX, width: panelWidth.value };
  event.currentTarget.setPointerCapture(event.pointerId);
};
const onResize = event => drag && resize(drag.width + drag.x - event.clientX);
const endResize = () => {
  drag = null;
  window.localStorage.setItem(PANEL_KEY, String(panelWidth.value));
};

const pillText = computed(() => {
  if (ai.pending.value) return 'IA respondendo…';
  if (briefUnseen.value) return 'Análise pronta';
  return 'Pergunte para IA';
});
const tabs = computed(() => [
  { key: 'chat', label: 'Conversa' },
  ...(brief.value ? [{ key: 'analysis', label: 'Análise' }] : []),
  { key: 'memory', label: 'Memória' },
]);
</script>

<template>
  <component
    :is="isDocked ? 'aside' : RottaWindow"
    v-if="isOpen"
    v-bind="
      isDocked
        ? {
            class: 'rotta-fin ai-dock',
            style: { width: `${panelWidth}px` },
            'aria-label': 'Pergunte para IA',
          }
        : {
            label: 'Pergunte para IA',
            pill: pillText,
            width: 480,
            height: 720,
            minWidth: 360,
            minHeight: 420,
            side: true,
            flush: true,
            storageKey: 'rotta-ai-frame',
            pillSlot: 1,
            minimized: rottaAiWindow.minimized,
            'onUpdate:minimized': value => {
              rottaAiWindow.minimized = value;
            },
            onClose: closeRottaAi,
          }
    "
  >
    <template v-if="!isDocked" #center>
      <AiTabs
        :tabs="tabs"
        :current="view"
        :unseen="briefUnseen ? 'analysis' : ''"
        aria-label="Pergunte para IA"
        @select="show"
      />
    </template>
    <template v-if="!isDocked && canDock" #actions>
      <button
        type="button"
        class="ai-head__btn"
        aria-label="Fixar ao lado da conversa"
        title="Fixar ao lado da conversa"
        @click="dockRottaAi(true)"
      >
        <span class="i-lucide-panel-right size-4" aria-hidden="true" />
      </button>
    </template>
    <template v-if="!isDocked" #pill-icon>
      <span class="i-lucide-message-circle-question size-4" />
    </template>
    <template #default>
      <div class="ai-root">
        <template v-if="isDocked">
          <div
            role="separator"
            tabindex="0"
            aria-orientation="vertical"
            aria-label="Largura do painel da IA"
            :aria-valuemin="340"
            :aria-valuemax="maxPanel"
            :aria-valuenow="panelWidth"
            class="ai-dock__edge"
            @pointerdown="startResize"
            @pointermove="onResize"
            @lostpointercapture="endResize"
            @keydown.left.prevent="resize(panelWidth + 24)"
            @keydown.right.prevent="resize(panelWidth - 24)"
            @keyup="endResize"
          />
          <header class="ai-dock__head">
            <AiTabs
              :tabs="tabs"
              :current="view"
              :unseen="briefUnseen ? 'analysis' : ''"
              aria-label="Pergunte para IA"
              @select="show"
            />
            <button
              type="button"
              class="ai-head__btn"
              aria-label="Soltar em janela"
              title="Soltar em janela"
              @click="dockRottaAi(false)"
            >
              <span
                class="i-lucide-picture-in-picture-2 size-4"
                aria-hidden="true"
              />
            </button>
            <button
              type="button"
              class="ai-head__btn"
              aria-label="Fechar"
              title="Fechar"
              @click="closeRottaAi"
            >
              <span class="i-lucide-x size-4" aria-hidden="true" />
            </button>
          </header>
        </template>

        <AiMemory v-if="view === 'memory'" />
        <div v-else-if="!conversationId" class="ai-none">
          <p>Abra a conversa de um cliente para perguntar sobre ele.</p>
        </div>
        <template v-else>
          <p v-if="clientName" class="ai-client">
            Sobre <strong>{{ clientName }}</strong>
          </p>
          <div v-if="view === 'analysis'" class="ai-analysis">
            <ConversationAiBrief
              :brief="brief"
              :conversation-id="conversationId"
            />
          </div>
          <AiChat
            v-else
            :key="conversationId"
            :ai="ai"
            :conversation-id="conversationId"
            :client-name="clientName"
            @ask="ask({ text: $event })"
            @use="useText"
            @open-window="openWindow"
            @correct="correct"
            @open-memory="show('memory')"
          />
          <AiComposer
            ref="composer"
            v-model:draft="draft"
            v-model:deep="deep"
            :conversation-id="conversationId"
            :busy="ai.pending.value"
            :disabled="ai.failed.value"
            @send="ask"
          />
        </template>
      </div>
    </template>
  </component>
</template>

<style src="../RottaPayments/tokens.css"></style>

<style src="./ai.css"></style>

<style scoped>
.ai-root {
  position: relative;
  display: flex;
  flex-direction: column;
  height: 100%;
  min-height: 0;
}

.ai-head__btn {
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
}

@media (hover: hover) and (pointer: fine) {
  .ai-head__btn:hover {
    color: var(--f-ink);
    background: var(--f-field);
  }
}

.ai-client {
  flex: 0 0 auto;
  padding: 0.4375rem 1rem;
  margin: 0;
  overflow: hidden;
  font-size: 0.75rem;
  color: var(--f-ink-2);
  text-overflow: ellipsis;
  white-space: nowrap;
  border-bottom: 1px solid var(--f-line);
}

.ai-client strong {
  font-weight: 600;
  color: var(--f-ink);
}

.ai-analysis {
  flex: 1 1 auto;
  min-height: 0;
  padding: 1rem;
  overflow-y: auto;
  scrollbar-width: thin;
}

.ai-none {
  display: grid;
  height: 100%;
  padding: 2rem;
  place-items: center;
  font-size: 0.875rem;
  color: var(--f-ink-2);
  text-align: center;
}

.ai-dock {
  position: relative;
  flex: 0 0 auto;
  height: 100%;
  background: var(--f-paper);
  border-inline-start: 1px solid var(--f-line);
}

.ai-dock__head {
  display: flex;
  flex: 0 0 auto;
  gap: 0.25rem;
  align-items: center;
  height: 3.25rem;
  padding: 0 0.625rem 0 0.875rem;
  border-bottom: 1px solid var(--f-line);
}

.ai-dock__head .ai-tabs {
  flex: 1 1 auto;
}

.ai-dock__edge {
  position: absolute;
  inset-block: 0;
  left: -0.25rem;
  z-index: 1;
  width: 0.625rem;
  touch-action: none;
  cursor: col-resize;
  border-inline-start: 2px solid transparent;
}

.ai-dock__edge:hover,
.ai-dock__edge:focus-visible {
  border-color: var(--f-accent);
}
</style>
