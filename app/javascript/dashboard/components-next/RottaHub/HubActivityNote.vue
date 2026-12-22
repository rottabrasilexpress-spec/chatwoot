<script setup>
import { computed } from 'vue';
import { useStore } from 'vuex';
import { useI18n } from 'vue-i18n';
import HubSeal from './HubSeal.vue';
import { openHubDoc } from 'dashboard/helper/hubDocWindow';
import { noticeStatus } from 'dashboard/helper/hubClientNotice';
import {
  HUB_DOC_KEYS,
  hubDoc,
  readHubTrail,
} from 'dashboard/helper/rottaHubTrail';

// Activity line written by RottaHub::Notes when a document changes in the
// hub. It never reaches the client: activity messages are not sent out.
const props = defineProps({
  content: { type: String, default: '' },
  note: { type: Object, required: true },
});

const store = useStore();
const { t } = useI18n();

const contact = computed(() => {
  const senderId = store.getters.getSelectedChat?.meta?.sender?.id;
  return senderId ? store.getters['contacts/getContact'](senderId) : {};
});

const text = computed(() =>
  props.content.replace(/^Hub Rotta\s*·\s*/, '').trim()
);
const docKey = computed(() =>
  HUB_DOC_KEYS.includes(props.note.doc) ? props.note.doc : ''
);
const freightId = computed(
  () => props.note.freightId || props.note.freight_id || ''
);

// Right after the document goes out, the next step is telling the client: the
// button opens the ready text while their signature is missing.
const canNotify = computed(() => {
  if (props.note.kind !== 'sent' || !docKey.value) return false;
  const freight = readHubTrail(contact.value)?.freights.find(
    item => item.id === freightId.value
  );
  return (
    noticeStatus(
      docKey.value,
      freight && hubDoc(freight, docKey.value),
      contact.value?.phone_number
    ) === 'send'
  );
});

const openDoc = () =>
  openHubDoc({
    contact: contact.value,
    conversationId: store.getters.getSelectedChat?.id,
    freightId: freightId.value,
    docKey: docKey.value,
  });
</script>

<template>
  <span class="flex min-w-0 items-center gap-2">
    <HubSeal :state="note.state" size="sm" />
    <span class="min-w-0" :title="text">{{ text }}</span>
    <button
      v-if="docKey && freightId"
      type="button"
      class="shrink-0 rounded font-medium text-n-blue-11 hover:underline focus-visible:outline focus-visible:outline-2 focus-visible:outline-n-brand"
      @click="openDoc"
    >
      {{ t(canNotify ? 'ROTTA_HUB.NOTE.NOTIFY' : 'ROTTA_HUB.NOTE.OPEN') }}
    </button>
  </span>
</template>
