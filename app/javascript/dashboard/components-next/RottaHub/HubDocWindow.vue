<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, defineAsyncComponent, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useRouter } from 'vue-router';
import { useStore } from 'vuex';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { useAlert } from 'dashboard/composables';
import { LARGE_WINDOW } from 'dashboard/composables/useFloatingWindow';
import { frontendURL } from 'dashboard/helper/URLHelper';
import RottaHubAPI from 'dashboard/api/rottaHub';
import calendarAPI from 'dashboard/api/rottaCalendar';
import { pickupRevision } from 'dashboard/composables/useRottaPickupDialog';
import RottaWindow from 'dashboard/components-next/RottaWindow/RottaWindow.vue';
import ClientNoticeCard from './ClientNoticeCard.vue';
import FreightDriverCard from './FreightDriverCard.vue';
import FreightPass from './FreightPass.vue';
import HubDocCard from './HubDocCard.vue';
import HubRoute from './HubRoute.vue';
import InventorySheet from './InventorySheet.vue';
import MoveBar from 'dashboard/components-next/RottaMoves/MoveBar.vue';
import { docName } from './hubText';
import { openDocMaker } from 'dashboard/helper/docMaker';
import { closeHubDoc, hubDocWindow } from 'dashboard/helper/hubDocWindow';
import { putSigningVideo } from 'dashboard/helper/signingVideo';
import {
  clientFirstName,
  noticeStatus,
} from 'dashboard/helper/hubClientNotice';
import {
  hubDoc,
  hubDocUrl,
  hubFreightClosed,
  openHub,
  readHubTrail,
} from 'dashboard/helper/rottaHubTrail';

// The contract, the service order and the inventory of a freight in one
// window: who signed, the ready message for the client, the driver and the
// WhatsApp group. Reads the contact live, so a signature that lands while it
// is open shows up in place.
const DriverGroupCard = defineAsyncComponent(
  () => import('./DriverGroupCard.vue')
);

const { t } = useI18n();
const store = useStore();
const router = useRouter();
const windowRef = ref(null);

const liveContact = (id, snapshot) => {
  const stored = store.getters['contacts/getContact'](id);
  if (stored?.custom_attributes?.rotta_hub) return stored;
  return snapshot || stored || {};
};
const contact = computed(() =>
  liveContact(hubDocWindow.contactId, hubDocWindow.contact)
);
const docKey = computed(() => hubDocWindow.docKey);
const trail = computed(() => readHubTrail(contact.value));
const freight = computed(
  () =>
    trail.value?.freights.find(item => item.id === hubDocWindow.freightId) || {
      ...hubDocWindow.dates,
      id: hubDocWindow.freightId,
      docs: {},
    }
);
const doc = computed(() => hubDoc(freight.value, docKey.value));
// Label "Clientes Fechados" or a contract on ClickSign: either one is enough.
const isClosed = computed(
  () => hubDocWindow.closed || hubFreightClosed(freight.value)
);
const title = computed(() => {
  const who = clientFirstName(contact.value.name);
  const what = docName(t, docKey.value, true);
  return who ? `${what} de ${who}` : what;
});

// A document not sent yet (or one that has to be redone) is made in the chat,
// from the check of the data to ClickSign.
const FILL_IN_CHAT = [
  'missing',
  'refused',
  'expired',
  'failed',
  'canceled',
  'archived',
];
const canFillInChat = computed(
  () => Boolean(freight.value.id) && FILL_IN_CHAT.includes(doc.value.state)
);
// The inventory of a closed client goes straight to it; the others show this
// window first, with the button.
const fillsInChat = computed(
  () => isClosed.value && canFillInChat.value && docKey.value === 'inventory'
);
const MAKE_TEXT = {
  contract: ['Fazer o contrato', 'Fazer outro contrato'],
  service_order: ['Fazer a ordem de serviço', 'Fazer outra ordem de serviço'],
  inventory: ['Fazer o inventário', 'Fazer outro inventário'],
};
const makeText = computed(
  () => MAKE_TEXT[docKey.value][doc.value.state === 'missing' ? 0 : 1]
);

const DRIVER_DOCS = ['inventory', 'service_order'];
const showsDriver = computed(
  () =>
    isClosed.value &&
    Boolean(freight.value.id) &&
    DRIVER_DOCS.includes(docKey.value)
);
const linked = ref(null);
const linkedLoading = ref(false);
const unlinkAsk = ref(false);
const linkedDriver = computed(() => linked.value?.driver || null);

// The days the calendar shows for this freight, and what already happened.
const calendarMove = ref(null);
const move = computed(() =>
  calendarMove.value?.freight?.id === freight.value.id
    ? calendarMove.value
    : null
);
const loadMove = async () => {
  const { conversationId } = hubDocWindow;
  if (!conversationId) return;
  try {
    const { data } = await calendarAPI.move(conversationId);
    if (conversationId === hubDocWindow.conversationId)
      calendarMove.value = data?.move || null;
  } catch (error) {
    // The dates of the contract are shown.
  }
};
watch(pickupRevision, () => {
  if (hubDocWindow.open) loadMove();
});

// The hub may have no phone for the driver when it was typed only at the
// moment of sending to ClickSign: use the one that got the document.
const driverPhone = computed(() => {
  if (linkedDriver.value?.phone) return String(linkedDriver.value.phone);
  const signer = DRIVER_DOCS.flatMap(
    key => hubDoc(freight.value, key).signers || []
  ).find(item => item.role === 'driver' && item.phone);
  return String(signer?.phone || '');
});

const loadLinked = async () => {
  const { id } = freight.value;
  const contactId = contact.value.id;
  if (!showsDriver.value || !contactId) return;
  linkedLoading.value = true;
  try {
    const { data } = await RottaHubAPI.freightDriver(contactId, id);
    if (freight.value.id === id) linked.value = data;
  } catch (error) {
    if (freight.value.id === id) linked.value = null;
  } finally {
    if (freight.value.id === id) linkedLoading.value = false;
  }
};
const driverCard = computed(() => ({
  contactId: contact.value.id,
  freightId: freight.value.id,
  linked: linked.value,
  phone: driverPhone.value,
  loading: linkedLoading.value,
}));
const onUnlinked = () => {
  linked.value = { driver: null, files: 0 };
};

// The inventory pop-up keeps its own client: it can stay minimised, with the
// documents in it, while this window moves on to somebody else.
const inventorySheet = ref(null);
const sheet = ref(null);
const sheetContact = computed(() =>
  sheet.value ? liveContact(sheet.value.contactId, sheet.value.contact) : {}
);
const BUSY =
  'Há um documento em preenchimento. Conclua ou feche antes de abrir outro.';
const openSheet = async request => {
  if (
    inventorySheet.value?.isBusy() &&
    sheet.value.freightId !== request.freightId
  ) {
    inventorySheet.value.restore();
    useAlert(BUSY);
    return;
  }
  sheet.value = request;
  await nextTick();
  const target = readHubTrail(sheetContact.value)?.freights.find(
    item => item.id === request.freightId
  );
  inventorySheet.value?.open(target || { id: request.freightId });
};
const target = () => ({
  contactId: contact.value.id,
  contact: contact.value,
  conversationId: hubDocWindow.conversationId,
  freightId: freight.value.id,
});
// "Trocar motorista": his papers first, then the document he signs.
const openDriver = () => {
  const request = { ...target(), next: docKey.value };
  closeHubDoc();
  openSheet(request);
};
const makeDocument = () => {
  const request = { ...target(), type: docKey.value };
  closeHubDoc();
  if (!openDocMaker(request)) useAlert(BUSY);
};
const onDriverSaved = ({ freightId, contact: saved }) => {
  if (saved) store.dispatch('contacts/updateContact', saved);
  const request = sheet.value;
  openDocMaker({
    type: DRIVER_DOCS.includes(request.next) ? request.next : 'inventory',
    contactId: request.contactId,
    contact: saved || request.contact,
    conversationId: request.conversationId,
    freightId,
  });
};
// Another window (the document being made) asks for the driver's papers.
watch(
  () => hubDocWindow.driverSheet,
  request => {
    if (!request) return;
    hubDocWindow.driverSheet = null;
    openSheet(request);
  },
  { immediate: true }
);

// Another stop picked on the trail inside the window: Inventário goes to its
// own pop-up here too, the same as from the conversation header.
const selectDoc = key => {
  hubDocWindow.docKey = key;
  if (fillsInChat.value) makeDocument();
  else if (linked.value === null && !linkedLoading.value) loadLinked();
};

// Another move of the same client, in the same document.
const selectFreight = id => {
  if (id === hubDocWindow.freightId) return;
  hubDocWindow.freightId = id;
  linked.value = null;
  linkedLoading.value = false;
  loadLinked();
};

const loadContact = async () => {
  if (trail.value) return;
  try {
    await store.dispatch('contacts/show', { id: hubDocWindow.contactId });
  } catch (error) {
    // The window still opens, with what it has.
  }
};
watch(
  () => hubDocWindow.request,
  async request => {
    // Mounted only for the driver's papers.
    if (!request) return;
    linked.value = null;
    linkedLoading.value = false;
    calendarMove.value = null;
    loadMove();
    await loadContact();
    if (request !== hubDocWindow.request) return;
    if (fillsInChat.value) {
      makeDocument();
      return;
    }
    hubDocWindow.open = true;
    loadLinked();
    await nextTick();
    windowRef.value?.focus();
  },
  { immediate: true }
);

const isConversationOpen = computed(
  () =>
    Boolean(hubDocWindow.conversationId) &&
    Number(store.getters.getSelectedChat?.id) ===
      Number(hubDocWindow.conversationId)
);
const openConversation = () =>
  router.push(
    frontendURL(
      `accounts/${store.getters.getCurrentAccountId}/conversations/${hubDocWindow.conversationId}`
    )
  );
// Goes to the message field as a draft: sending is always the agent's click.
const insertNotice = text => {
  emitter.emit(BUS_EVENTS.INSERT_CONVERSATION_AI_BRIEF_DRAFT, {
    conversationId: hubDocWindow.conversationId,
    text,
    onInserted: () => {
      useAlert('Mensagem no campo de texto. Confira e envie.');
      hubDocWindow.minimized = true;
    },
  });
};
const isPuttingVideo = ref(false);
const insertVideo = async caption => {
  if (isPuttingVideo.value) return;
  isPuttingVideo.value = true;
  const { ok, notice } = await putSigningVideo({
    conversationId: hubDocWindow.conversationId,
    ...(caption && { caption }),
  });
  isPuttingVideo.value = false;
  useAlert(notice);
  if (ok) hubDocWindow.minimized = true;
};
const hasNotice = computed(
  () =>
    noticeStatus(docKey.value, doc.value, contact.value.phone_number) === 'send'
);

const goToHub = () =>
  openHub(hubDocUrl(trail.value?.hubUrl, freight.value.id, docKey.value));
</script>

<template>
  <RottaWindow
    v-if="hubDocWindow.open"
    ref="windowRef"
    v-model:minimized="hubDocWindow.minimized"
    :label="title"
    v-bind="LARGE_WINDOW"
    @close="closeHubDoc"
  >
    <template #center>
      <HubRoute
        :freight="freight"
        size="sm"
        interactive
        :current-key="docKey"
        class="hub-win__route"
        @select="selectDoc"
      />
    </template>
    <template #actions>
      <button
        type="button"
        class="fin-btn is-soft hub-win__open"
        :aria-label="t('ROTTA_HUB.DIALOG.OPEN')"
        :title="t('ROTTA_HUB.DIALOG.OPEN')"
        @click="goToHub"
      >
        <span class="hub-win__open-text">{{ t('ROTTA_HUB.DIALOG.OPEN') }}</span>
        <span class="i-lucide-external-link size-3.5" aria-hidden="true" />
      </button>
    </template>

    <div class="hub-win">
      <MoveBar
        :contact="contact"
        :freight-id="freight.id || ''"
        :conversation-id="hubDocWindow.conversationId"
        @select="selectFreight"
      />
      <FreightPass
        :contact="contact"
        :freight="freight"
        :closed="isClosed"
        :move="move"
      />
      <div
        class="hub-win__grid"
        :class="{ 'is-double': showsDriver || hasNotice }"
      >
        <div class="hub-win__column">
          <HubDocCard :contact="contact" :doc="doc" :doc-key="docKey" />
          <button
            v-if="canFillInChat"
            type="button"
            class="fin-btn is-main hub-win__fill"
            @click="makeDocument"
          >
            <span class="i-lucide-file-signature size-4" aria-hidden="true" />
            {{ makeText }}
          </button>
          <!-- While the client has to sign, the message takes the right side
               and the driver goes below the document. -->
          <FreightDriverCard
            v-if="showsDriver && hasNotice"
            v-bind="driverCard"
            class="hub-win__driver"
            @asking="unlinkAsk = $event"
            @unlinked="onUnlinked"
            @register="openDriver"
          />
          <ClientNoticeCard
            v-else-if="!hasNotice"
            :contact="contact"
            :doc="doc"
            :doc-key="docKey"
          />
        </div>
        <ClientNoticeCard
          v-if="hasNotice"
          :contact="contact"
          :doc="doc"
          :doc-key="docKey"
          :conversation-id="hubDocWindow.conversationId"
          :is-conversation-open="isConversationOpen"
          :delivered="Boolean(move?.done?.delivery)"
          class="hub-win__notice"
          @insert="insertNotice"
          @insert-video="insertVideo"
          @open-conversation="openConversation"
        />
        <FreightDriverCard
          v-else-if="showsDriver"
          v-bind="driverCard"
          class="hub-win__driver"
          @asking="unlinkAsk = $event"
          @unlinked="onUnlinked"
          @register="openDriver"
        />
      </div>
      <DriverGroupCard
        v-if="showsDriver && linkedDriver && !unlinkAsk"
        :contact="contact"
        :freight-id="freight.id || ''"
        :driver-phone="driverPhone"
        :driver-name="linkedDriver.name || ''"
        :start-open="false"
      />
    </div>
  </RottaWindow>
  <InventorySheet
    v-if="sheet"
    ref="inventorySheet"
    :contact="sheetContact"
    @done="onDriverSaved"
  />
</template>

<style scoped>
.hub-win {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
  min-width: 0;
}

.hub-win__grid {
  display: grid;
  gap: 0.875rem;
  align-items: start;
  min-width: 0;
}

/* One column: document, message for the client, driver. */
.hub-win__column {
  display: contents;
}

.hub-win__notice {
  order: 1;
}

.hub-win__driver {
  order: 2;
}

.hub-win__fill {
  min-height: 2.625rem;
}

/* The three documents side by side on a phone, without the line between. */
@media (max-width: 720px) {
  .hub-win__route :deep(li[aria-hidden]) {
    display: none;
  }
}

/* A window made narrow keeps the title bar in one line. */
@container rw-bar (max-width: 42rem) {
  .hub-win__route :deep(li[aria-hidden]),
  .hub-win__open-text {
    display: none;
  }
}

@container (min-width: 44rem) {
  .hub-win__grid.is-double {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }

  .hub-win__column {
    display: flex;
    flex-direction: column;
    gap: 0.875rem;
    min-width: 0;
  }
}
</style>
