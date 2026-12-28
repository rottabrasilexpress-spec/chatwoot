<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, nextTick, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import { useStore } from 'vuex';
import { frontendURL } from 'dashboard/helper/URLHelper';
import { useAlert } from 'dashboard/composables';
import { LARGE_WINDOW } from 'dashboard/composables/useFloatingWindow';
import { notifyClosedLabels } from 'dashboard/helper/rottaClosedLabels';
import { clientFirstName } from 'dashboard/helper/hubClientNotice';
import { closeDocMaker, docMaker } from 'dashboard/helper/docMaker';
import { putSigningVideo } from 'dashboard/helper/signingVideo';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { openMoveDialog } from 'dashboard/helper/moveDialog';
import { openDriverSheet, openHubDoc } from 'dashboard/helper/hubDocWindow';
import {
  hubDoc,
  hubDocUrl,
  openHub,
  readHubTrail,
} from 'dashboard/helper/rottaHubTrail';
import RottaWindow from 'dashboard/components-next/RottaWindow/RottaWindow.vue';
import DocCheckStep from './DocCheckStep.vue';
import DocPdfStep from './DocPdfStep.vue';
import DocSendStep from './DocSendStep.vue';
import DocSteps from './DocSteps.vue';
import DocTrackStep from './DocTrackStep.vue';
import { PROFILE_KEY, profileUpdate } from 'dashboard/helper/rottaProfileDraft';
import { DOC_TYPES } from './docFields';
import { STEPS, useDocMaker } from './useDocMaker';

// A contract, an inventory or a service order from start to end in the chat:
// check, see the PDF, send to ClickSign, follow. The hub keeps everything.
const store = useStore();
const router = useRouter();
const contact = computed(() => {
  const saved = store.getters['contacts/getContact'](docMaker.contactId);
  return saved?.id ? saved : docMaker.contact || {};
});
const maker = useDocMaker({
  contact,
  onContact: data => store.dispatch('contacts/updateContact', data),
  onLabels: labels => {
    if (labels.status !== 'sem_data')
      notifyClosedLabels(labels, store.getters['labels/getLabels']);
    else
      useAlert(
        'Sem dia certo de coleta: a etiqueta muda quando o contrato for enviado.'
      );
  },
});
const {
  canGoToSend,
  changed,
  checking,
  searching,
  error,
  holding,
  live,
  loadError,
  loading,
  pendingNotices,
  progress,
  reading,
  signedMove,
  slow,
  step,
  working,
} = maker;

// What was confirmed is already in the profile, even if the window is closed
// before the contract goes on.
const keepServices = async patch => {
  if (!contact.value.id || !maker.followsProfile()) return;
  try {
    await store.dispatch('contacts/update', {
      id: contact.value.id,
      customAttributes: profileUpdate(
        contact.value.custom_attributes?.[PROFILE_KEY],
        patch
      ),
    });
    useAlert('Serviços atualizados no contrato e no perfil.');
  } catch (failed) {
    useAlert(
      'Mudou no contrato, mas o perfil não salvou agora. Ele acompanha quando você avançar.'
    );
  }
};
const windowRef = ref(null);
const bodyRef = ref(null);
const doc = computed(() => DOC_TYPES[docMaker.type]);
const title = computed(() => {
  const who = clientFirstName(contact.value.name);
  return who ? `${doc.value.name} de ${who}` : doc.value.name;
});
const position = computed(() => STEPS.indexOf(step.value));
const goBack = index => {
  if (index < position.value && position.value < 3 && !working.value)
    step.value = STEPS[index];
};
watch(step, (now, before) => {
  // Coming back from a send that failed, the reason has to stay.
  if (now === 'send' && before === 'pdf') error.value = '';
  nextTick(() => bodyRef.value?.scrollTo({ top: 0 }));
});
watch(
  () => docMaker.request,
  () => nextTick(() => windowRef.value?.focus())
);

// Leaving with something typed asks once.
const asking = ref(false);
const close = () => {
  if (docMaker.busy && step.value !== 'track' && !asking.value) {
    docMaker.minimized = false;
    asking.value = true;
    return;
  }
  asking.value = false;
  closeDocMaker();
};
watch(step, () => {
  asking.value = false;
});

const WORKING = {
  save: 'Salvando no hub…',
  draw: 'Montando o PDF…',
  attach: 'Guardando o documento…',
  send: 'Enviando…',
};
const checkText = computed(() => {
  if (loading.value || loadError.value || signedMove.value) return '';
  if (reading.value === 'reading') return 'Lendo o documento do cliente';
  if (searching.value) return 'Procurando o documento na conversa';
  if (holding.value.length)
    return `Falta: ${holding.value
      .slice(0, 3)
      .map(field => field.label)
      .join(', ')}${holding.value.length > 3 ? '…' : ''}`;
  return checking.value
    ? 'Pode seguir: a IA avisa se algo mudar.'
    : 'Ao seguir, os dados ficam salvos no hub.';
});
const canDraw = computed(
  () =>
    !loading.value &&
    !loadError.value &&
    !signedMove.value &&
    !working.value &&
    reading.value !== 'reading' &&
    !holding.value.length
);
// A concluded move takes no other contract: the client is moving again.
const isConcluded = computed(() =>
  ['finished', 'canceled'].includes(
    readHubTrail(contact.value)?.freights.find(
      item => item.id === signedMove.value
    )?.status
  )
);
const askMove = () =>
  openMoveDialog({
    contact: contact.value,
    contactId: docMaker.contactId,
    conversationId: docMaker.conversationId,
    freightId: signedMove.value,
    choice: 'new',
    messageId: docMaker.messageId,
  });
const keepMove = () => {
  docMaker.sameMove = true;
  maker.start();
};
const goToProblem = async () => {
  const field = bodyRef.value?.querySelector('.doc-field.is-stop');
  field?.scrollIntoView({ block: 'center', behavior: 'smooth' });
  field
    ?.querySelector('input, textarea, button')
    ?.focus({ preventScroll: true });
};

// One click sends. The button stays still for a moment when this step opens:
// a double click on the one before must not send anything.
const GUARD_MS = 700;
let sendOpenedAt = 0;
watch(step, value => {
  if (value === 'send') sendOpenedAt = Date.now();
});
const send = () => {
  if (Date.now() - sendOpenedAt >= GUARD_MS) maker.send();
};

// The driver's papers are read in their own pop-up; this window comes back
// with him filled in.
const changeDriver = async () => {
  if (changed.value.length && !(await maker.saveNow())) return;
  const { contactId, conversationId, freightId, type } = docMaker;
  const snapshot = contact.value;
  closeDocMaker();
  openDriverSheet({
    contactId,
    contact: snapshot,
    conversationId,
    freightId,
    next: type,
  });
};
watch(loading, value => {
  const needsDriver =
    !value && !loadError.value && docMaker.type !== 'contract';
  if (needsDriver && !maker.form.driverName) changeDriver();
});
const fixSigner = async role => {
  step.value = 'check';
  await nextTick();
  await nextTick();
  const key = role === 'driver' ? 'driverPhone' : 'phone';
  const field = bodyRef.value?.querySelector(`[data-field="${key}"]`);
  field?.scrollIntoView({ block: 'center' });
  field?.querySelector('input')?.focus({ preventScroll: true });
};
const openCurrent = () => {
  const { contactId, conversationId, freightId, type } = docMaker;
  const snapshot = contact.value;
  closeDocMaker();
  openHubDoc({
    contact: snapshot,
    contactId,
    conversationId,
    freightId,
    docKey: type,
    closed: true,
  });
};
const trail = computed(() => readHubTrail(contact.value));
const goToHub = () =>
  openHub(hubDocUrl(trail.value?.hubUrl, docMaker.freightId, docMaker.type));
// What the last step shows of this move: the document as it is signed, and the
// route for the message.
const sentDoc = computed(() => {
  const freight = trail.value?.freights.find(
    item => item.id === docMaker.freightId
  );
  return hubDoc(freight, docMaker.type);
});
const cityOf = address => {
  const text = String(address || '').replace(/,?\s*\d{5}-?\d{3}\s*$/, '');
  const [, city] = text.match(/([^,]+?)\s*[-/]\s*[A-Z]{2}\s*$/) || [];
  return city?.split(' - ').pop().trim() || '';
};
const move = computed(() => ({
  from: cityOf(maker.form.originAddress),
  to: cityOf(maker.form.destinationAddress),
  driver: maker.form.driverName,
}));
const isConversationOpen = computed(
  () =>
    Boolean(docMaker.conversationId) &&
    Number(store.getters.getSelectedChat?.id) ===
      Number(docMaker.conversationId)
);
const openConversation = () =>
  router.push(
    frontendURL(
      `accounts/${store.getters.getCurrentAccountId}/conversations/${docMaker.conversationId}`
    )
  );
// Both go to the message field: sending is always the agent's click.
const insertNotice = text =>
  emitter.emit(BUS_EVENTS.INSERT_CONVERSATION_AI_BRIEF_DRAFT, {
    conversationId: docMaker.conversationId,
    text,
    onInserted: () => {
      useAlert('Mensagem no campo de texto. Confira e envie.');
      docMaker.minimized = true;
    },
  });
const isPuttingVideo = ref(false);
const insertVideo = async caption => {
  if (isPuttingVideo.value) return;
  isPuttingVideo.value = true;
  const { ok, notice } = await putSigningVideo({
    conversationId: docMaker.conversationId,
    ...(caption && { caption }),
  });
  isPuttingVideo.value = false;
  useAlert(notice);
  if (ok) docMaker.minimized = true;
};
const finished = computed(
  () => progress.value?.job === 'completed' || slow.value
);
</script>

<template>
  <RottaWindow
    ref="windowRef"
    v-model:minimized="docMaker.minimized"
    :label="title"
    v-bind="LARGE_WINDOW"
    flush
    @close="close"
  >
    <template #center>
      <p class="doc-maker__title">
        <span class="size-4" :class="doc.icon" aria-hidden="true" />
        {{ title }}
      </p>
    </template>

    <div class="doc-maker">
      <DocSteps
        :position="position"
        :locked="Boolean(working)"
        @back="goBack"
      />

      <div
        ref="bodyRef"
        class="doc-maker__body"
        :class="{ 'is-pdf': step === 'pdf' }"
      >
        <div v-if="loading" class="doc-maker__state" aria-live="polite">
          <span
            class="i-lucide-loader-circle size-6 motion-safe:animate-spin"
            aria-hidden="true"
          />
          <p>Buscando os dados na conversa e no hub…</p>
        </div>
        <div v-else-if="loadError" class="doc-maker__state" role="alert">
          <span class="i-lucide-cloud-off size-6" aria-hidden="true" />
          <p>{{ loadError }}</p>
          <button type="button" class="fin-btn is-main" @click="maker.start()">
            Tentar de novo
          </button>
        </div>
        <div v-else-if="signedMove" class="doc-maker__state">
          <span class="i-lucide-truck size-6" aria-hidden="true" />
          <p>
            <strong>O contrato deste cliente já foi assinado.</strong>
            Ele vai fazer outro transporte?
          </p>
          <button type="button" class="fin-btn is-main" @click="askMove">
            Sim, é um novo transporte
          </button>
          <button
            v-if="!isConcluded"
            type="button"
            class="fin-btn"
            @click="keepMove"
          >
            Não, é outro contrato do mesmo
          </button>
        </div>
        <template v-else>
          <p v-if="error" class="doc-maker__error" role="alert">
            <span class="i-lucide-circle-alert size-4" aria-hidden="true" />
            <span>{{ error }}</span>
          </p>
          <DocCheckStep
            v-if="step === 'check'"
            :type="docMaker.type"
            :maker="maker"
            @driver="changeDriver"
            @services="keepServices"
          />
          <DocPdfStep
            v-else-if="step === 'pdf'"
            :type="docMaker.type"
            :maker="maker"
            @current="openCurrent"
          />
          <DocSendStep
            v-else-if="step === 'send'"
            :maker="maker"
            @fix="fixSigner"
          />
          <DocTrackStep
            v-else
            :type="docMaker.type"
            :maker="maker"
            :contact="contact"
            :doc="sentDoc"
            :move="move"
            :conversation-id="docMaker.conversationId"
            :is-conversation-open="isConversationOpen"
            @insert="insertNotice"
            @insert-video="insertVideo"
            @open-conversation="openConversation"
          />
        </template>
      </div>

      <footer
        v-if="asking"
        class="doc-maker__foot"
        role="alertdialog"
        aria-label="Fechar sem enviar"
      >
        <p>
          <strong>Fechar sem enviar?</strong>
          O que você mudou depois do último PDF se perde.
        </p>
        <button type="button" class="fin-btn" @click="asking = false">
          Continuar aqui
        </button>
        <button type="button" class="fin-btn is-main" @click="close">
          Fechar
        </button>
      </footer>
      <footer v-else class="doc-maker__foot">
        <template v-if="step === 'check'">
          <button
            v-if="trail?.hubUrl && docMaker.freightId"
            type="button"
            class="fin-btn is-plain doc-maker__hub"
            @click="goToHub"
          >
            Abrir no hub
          </button>
          <p aria-live="polite">
            <button
              v-if="checkText.startsWith('Falta')"
              type="button"
              class="doc-maker__missing"
              @click="goToProblem"
            >
              {{ checkText }}
            </button>
            <template v-else>{{ checkText }}</template>
          </p>
          <button
            type="button"
            class="fin-btn is-main"
            :disabled="!canDraw"
            @click="maker.draw()"
          >
            <span
              v-if="working"
              class="i-lucide-loader-circle size-4 motion-safe:animate-spin"
              aria-hidden="true"
            />
            {{ WORKING[working] || 'Ver o PDF' }}
          </button>
        </template>
        <template v-else-if="step === 'pdf'">
          <button type="button" class="fin-btn" @click="step = 'check'">
            Corrigir dados
          </button>
          <p aria-live="polite">
            <template v-if="!live && pendingNotices">
              {{
                pendingNotices === 1
                  ? '1 aviso para conferir'
                  : `${pendingNotices} avisos para conferir`
              }}
            </template>
          </p>
          <button
            type="button"
            class="fin-btn is-main"
            :disabled="!canGoToSend"
            @click="step = 'send'"
          >
            Escolher prazo e enviar
          </button>
        </template>
        <template v-else-if="step === 'send'">
          <button
            type="button"
            class="fin-btn"
            :disabled="Boolean(working)"
            @click="step = 'pdf'"
          >
            Voltar ao PDF
          </button>
          <p />
          <button
            type="button"
            class="fin-btn is-main"
            :disabled="Boolean(working)"
            @click="send"
          >
            <span
              class="size-4"
              :class="
                working
                  ? 'i-lucide-loader-circle motion-safe:animate-spin'
                  : 'i-lucide-send'
              "
              aria-hidden="true"
            />
            <span aria-live="polite">
              {{ WORKING[working] || 'Enviar para assinatura' }}
            </span>
          </button>
        </template>
        <template v-else>
          <p />
          <button
            v-if="progress?.error"
            type="button"
            class="fin-btn is-main"
            @click="maker.start()"
          >
            Conferir e tentar de novo
          </button>
          <template v-else>
            <button type="button" class="fin-btn" @click="close">Fechar</button>
            <button
              v-if="finished"
              type="button"
              class="fin-btn"
              @click="openCurrent"
            >
              Abrir na trilha
            </button>
          </template>
        </template>
      </footer>
    </div>
  </RottaWindow>
</template>

<style scoped>
.doc-maker {
  display: flex;
  flex-direction: column;
  height: 100%;
  min-height: 0;
}

.doc-maker__title {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  margin: 0;
  overflow: hidden;
  font-size: 0.875rem;
  font-weight: 650;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.doc-maker__body {
  flex: 1 1 auto;
  min-height: 0;
  padding: 1rem;
  overflow-y: auto;
  overscroll-behavior: contain;
  scrollbar-width: thin;
  container-type: inline-size;
}

.doc-maker__state {
  display: grid;
  gap: 0.75rem;
  height: 100%;
  min-height: 12rem;
  font-size: 0.875rem;
  color: var(--f-ink-2);
  text-align: center;
  place-content: center;
  place-items: center;
}

.doc-maker__state p {
  max-width: 24rem;
  margin: 0;
}

.doc-maker__error {
  display: flex;
  gap: 0.5rem;
  padding: 0.75rem 0.875rem;
  margin: 0 0 1rem;
  font-size: 0.8125rem;
  color: var(--f-brick);
  background: var(--f-brick-soft);
  border-radius: 0.875rem;
}

.doc-maker__error > span:first-child {
  flex: 0 0 auto;
  margin-top: 0.125rem;
}

.doc-maker__foot {
  display: flex;
  flex: 0 0 auto;
  gap: 0.625rem;
  align-items: center;
  padding: 0.75rem 1rem calc(0.75rem + env(safe-area-inset-bottom));
  background: var(--f-paper);
  border-top: 1px solid var(--f-line);
}

.doc-maker__foot p {
  flex: 1 1 auto;
  min-width: 0;
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
  text-align: right;
}

.doc-maker__foot strong {
  color: var(--f-ink);
}

.doc-maker__foot .fin-btn {
  flex: 0 0 auto;
  min-height: 2.25rem;
}

.doc-maker__missing {
  padding: 0;
  font: inherit;
  color: var(--f-brick);
  text-align: right;
  text-decoration: underline;
  text-underline-offset: 2px;
  background: none;
  border: 0;
}

@media (max-width: 720px) {
  .doc-maker__body {
    padding: 0.75rem;
  }

  .doc-maker__foot {
    flex-wrap: wrap;
    padding-inline: 0.75rem;
  }

  .doc-maker__foot p {
    flex: 1 0 100%;
    order: -1;
    text-align: center;
  }

  .doc-maker__foot p:empty {
    display: none;
  }

  .doc-maker__missing {
    text-align: center;
  }

  .doc-maker__foot .fin-btn {
    flex: 1 1 auto;
    min-height: 2.75rem;
  }
}

@container (min-width: 46rem) {
  .doc-maker__body.is-pdf > :deep(.doc-pdf) {
    min-height: 0;
  }
}
</style>
