<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, nextTick, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import { useStore } from 'vuex';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { useAlert } from 'dashboard/composables';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { frontendURL } from 'dashboard/helper/URLHelper';
import { clientFirstName } from 'dashboard/helper/hubClientNotice';
import { hubReason, waitHubJob } from 'dashboard/helper/hubJob';
import { readHubTrail } from 'dashboard/helper/rottaHubTrail';
import {
  brazilToday,
  cancelDialog,
  canceledView,
  cancelMessage,
  closeCancelDialog,
} from 'dashboard/helper/moveCancel';
import CancelAsk from './CancelAsk.vue';
import RottaWindow from 'dashboard/components-next/RottaWindow/RottaWindow.vue';

// "Cliente desistiu" and what comes after it, for one freight of the client.
const store = useStore();
const router = useRouter();
const contact = computed(() => {
  const saved = store.getters['contacts/getContact'](cancelDialog.contactId);
  return saved?.custom_attributes?.rotta_hub
    ? saved
    : cancelDialog.contact || {};
});
const freight = computed(() =>
  readHubTrail(contact.value)?.freights.find(
    item => item.id === cancelDialog.freightId
  )
);
const firstName = computed(() => clientFirstName(contact.value.name));
const canceled = computed(() => canceledView(freight.value));
const message = computed(() => cancelMessage(freight.value, firstName.value));

const windowRef = ref(null);
const info = ref(null);
const loading = ref(false);
const busy = ref('');
const error = ref('');
const reason = ref('');
const detail = ref('');
const money = ref('');
const archive = ref(true);
const refundDay = ref(brazilToday());

const call = (op, payload = {}) =>
  RottaHubAPI.documents(cancelDialog.contactId, {
    op,
    conversation_id: cancelDialog.conversationId || undefined,
    freight_id: cancelDialog.freightId,
    ...payload,
  });
const load = async () => {
  const { request } = cancelDialog;
  loading.value = true;
  info.value = null;
  try {
    const { data } = await call('cancel_info');
    if (request === cancelDialog.request) info.value = data;
  } catch (failed) {
    if (request === cancelDialog.request) error.value = hubReason(failed);
  } finally {
    if (request === cancelDialog.request) loading.value = false;
  }
};
const reload = () => {
  error.value = '';
  load();
};
watch(
  () => cancelDialog.request,
  async () => {
    reason.value = '';
    detail.value = '';
    money.value = '';
    archive.value = true;
    refundDay.value = brazilToday();
    error.value = '';
    busy.value = '';
    if (!canceled.value) load();
    await nextTick();
    windowRef.value?.focus();
  },
  { immediate: true }
);
// The suggestion follows the reason; a choice already made for it is asked
// again, because the rule may be another one.
watch(reason, value => {
  money.value = info.value?.advice?.[value]?.money || '';
});

const run = async (op, payload, done) => {
  if (busy.value) return false;
  busy.value = op;
  error.value = '';
  try {
    const { data } = await call(op, payload);
    const result = await waitHubJob(data.job_id);
    if (result.contact)
      store.dispatch('contacts/updateContact', result.contact);
    useAlert(done);
    return true;
  } catch (failed) {
    error.value = hubReason(failed);
    // A payment marked meanwhile changes what is being decided.
    if (op === 'cancel_move') {
      money.value = '';
      load();
    }
    return false;
  } finally {
    busy.value = '';
  }
};
const cancel = () =>
  run(
    'cancel_move',
    {
      reason: reason.value,
      detail: detail.value,
      money: money.value || undefined,
      received: info.value.received,
      archive: archive.value,
    },
    'Frete cancelado. A mensagem para o cliente está pronta.'
  );
const refund = day =>
  run(
    'refund_move',
    { day: day || undefined },
    day ? 'Devolução anotada.' : 'Devolução desfeita.'
  );
const reactivate = async () => {
  if (await run('reactivate_move', {}, 'Frete reativado.')) closeCancelDialog();
};

// Archived, the conversation leaves the list and closes on the screen: the
// message field only exists after it is open again.
const wait = ms =>
  new Promise(resolve => {
    setTimeout(resolve, ms);
  });
const isOnScreen = id =>
  Number(store.getters.getSelectedChat?.id) === Number(id) &&
  Boolean(document.querySelector('.reply-box'));
const openConversation = async id => {
  if (isOnScreen(id)) return true;
  await router.push(
    frontendURL(
      `accounts/${store.getters.getCurrentAccountId}/conversations/${id}`
    )
  );
  const known = () => store.getters.getConversationById?.(Number(id));
  if (!known()) await store.dispatch('getConversation', id);
  if (known() && Number(store.getters.getSelectedChat?.id) !== Number(id))
    await store.dispatch('setActiveChat', { data: known() });
  for (let tries = 0; tries < 20 && !isOnScreen(id); tries += 1) {
    // eslint-disable-next-line no-await-in-loop
    await wait(250);
  }
  return isOnScreen(id);
};

const write = async () => {
  const { conversationId } = cancelDialog;
  if (!conversationId) {
    useAlert('Abra esta janela pela conversa do cliente.');
    return;
  }
  if (!(await openConversation(conversationId))) {
    useAlert('Não consegui abrir a conversa. Abra e clique aqui de novo.');
    return;
  }
  emitter.emit(BUS_EVENTS.INSERT_CONVERSATION_AI_BRIEF_DRAFT, {
    conversationId,
    text: message.value,
    onInserted: () => {
      useAlert('Mensagem no campo de texto. Confira e envie.');
      closeCancelDialog();
    },
  });
};
const close = () => {
  if (!busy.value) closeCancelDialog();
};
</script>

<template>
  <RottaWindow
    ref="windowRef"
    label="Cliente desistiu"
    :width="640"
    :height="780"
    :min-width="380"
    :min-height="420"
    :pill-slot="1"
    flush
    @close="close"
  >
    <template #center>
      <p class="cancel-dialog__bar">Cliente desistiu</p>
    </template>
    <CancelAsk
      v-model:reason="reason"
      v-model:detail="detail"
      v-model:money="money"
      v-model:archive="archive"
      v-model:refund-day="refundDay"
      :who="firstName || 'O cliente'"
      :info="info"
      :canceled="canceled"
      :message="message"
      :busy="busy"
      :loading="loading"
      :error="error"
      @cancel="cancel"
      @close="close"
      @reload="reload"
      @refund="refund"
      @reactivate="reactivate"
      @write="write"
    />
  </RottaWindow>
</template>

<style scoped>
.cancel-dialog__bar {
  margin: 0;
  overflow: hidden;
  font-size: 0.875rem;
  font-weight: 650;
  text-overflow: ellipsis;
  white-space: nowrap;
}
</style>
