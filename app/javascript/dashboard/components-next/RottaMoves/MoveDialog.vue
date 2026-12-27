<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, nextTick, reactive, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useStore } from 'vuex';
import { useAlert } from 'dashboard/composables';
import { hasUnsavedProfile } from 'dashboard/composables/useProfileDrafts';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { closeDocMaker, openDocMaker } from 'dashboard/helper/docMaker';
import { closeHubDoc } from 'dashboard/helper/hubDocWindow';
import { clientFirstName } from 'dashboard/helper/hubClientNotice';
import { hubReason, waitHubJob } from 'dashboard/helper/hubJob';
import { closeMoveDialog, moveDialog } from 'dashboard/helper/moveDialog';
import {
  hubSteps,
  moveNumber,
  readHubTrail,
} from 'dashboard/helper/rottaHubTrail';
import {
  docName,
  docStateText,
} from 'dashboard/components-next/RottaHub/hubText';
import MoveAsk from './MoveAsk.vue';
import RottaWindow from 'dashboard/components-next/RottaWindow/RottaWindow.vue';

// "Novo transporte": the same client moving again, or the documents of this
// move made once more. Says exactly what each one does before anything runs.
const { t } = useI18n();
const store = useStore();
const contact = computed(() => {
  const saved = store.getters['contacts/getContact'](moveDialog.contactId);
  return saved?.custom_attributes?.rotta_hub ? saved : moveDialog.contact || {};
});
const freight = computed(
  () =>
    readHubTrail(contact.value)?.freights.find(
      item => item.id === moveDialog.freightId
    ) || { docs: {} }
);
const who = computed(() => clientFirstName(contact.value.name) || 'Cliente');

const windowRef = ref(null);
const choice = ref('');
const info = ref(null);
const next = computed(
  () => (info.value?.number || moveNumber(freight.value)) + 1
);
const since = ref('');
const loading = ref(false);
const busy = ref(false);
const error = ref('');
const agreed = ref(false);
const picked = reactive(new Set());
let newId = '';

const NOTHING = ['missing', 'archived'];
const SIGNED = ['signed', 'partial'];
const docs = computed(() =>
  hubSteps(freight.value)
    .filter(step => !NOTHING.includes(step.doc.state))
    .map(step => ({
      ...step,
      name: docName(t, step.key, true),
      text: docStateText(t, step.doc),
    }))
);
const chosen = computed(() => docs.value.filter(item => picked.has(item.key)));
const hasSigned = computed(() =>
  chosen.value.some(item => SIGNED.includes(item.doc.state))
);
const toggle = key => {
  if (picked.has(key)) picked.delete(key);
  else picked.add(key);
  agreed.value = false;
};
const today = new Intl.DateTimeFormat('en-CA', {
  timeZone: 'America/Sao_Paulo',
}).format(new Date());

const call = (op, payload = {}) =>
  RottaHubAPI.documents(moveDialog.contactId, {
    op,
    conversation_id: moveDialog.conversationId || undefined,
    freight_id: moveDialog.freightId,
    ...payload,
  });
const load = async request => {
  info.value = null;
  since.value = '';
  loading.value = true;
  try {
    const { data } = await call('move_info');
    if (request !== moveDialog.request) return;
    info.value = data;
    since.value = data.since;
  } catch (failed) {
    if (request === moveDialog.request) error.value = hubReason(failed);
  } finally {
    if (request === moveDialog.request) loading.value = false;
  }
};
watch(
  () => moveDialog.request,
  async request => {
    choice.value = moveDialog.choice;
    error.value = '';
    agreed.value = false;
    busy.value = false;
    newId = crypto.randomUUID();
    picked.clear();
    docs.value.forEach(item => picked.add(item.key));
    load(request);
    await nextTick();
    windowRef.value?.focus();
  },
  { immediate: true }
);

const canGo = computed(() => {
  if (busy.value || loading.value || !info.value) return false;
  if (choice.value === 'new')
    return Boolean(since.value) && since.value <= today;
  if (choice.value === 'clear')
    return chosen.value.length > 0 && (!hasSigned.value || agreed.value);
  return choice.value === 'undo' && info.value.can_undo;
});

const job = async (op, payload) => {
  const { data } = await call(op, payload);
  return waitHubJob(data.job_id);
};
const DONE = {
  new: 'Novo transporte aberto. O anterior continua guardado.',
  clear: 'Documentos arquivados. Já dá para fazer de novo.',
  undo: 'Novo transporte desfeito.',
};
const run = async () => {
  if (!canGo.value) return;
  const { contactId, conversationId, freightId, messageId } = moveDialog;
  const done = choice.value;
  // The profile starts over with the transport: typed values would be lost.
  if (done !== 'clear' && hasUnsavedProfile(contactId)) {
    error.value =
      'O Perfil da mudança tem algo digitado que ainda não foi salvo. Salve ou descarte lá e clique aqui de novo.';
    return;
  }
  busy.value = true;
  error.value = '';
  try {
    let result;
    if (done === 'new')
      result = await job('new_move', { since: since.value, new_id: newId });
    else if (done === 'undo') result = await job('undo_move');
    else
      result = await job('clear', {
        types: chosen.value.map(item => item.key),
        accept_signed: agreed.value,
      });
    if (result.contact)
      store.dispatch('contacts/updateContact', result.contact);
    useAlert(DONE[done]);
    closeMoveDialog();
    closeHubDoc();
    closeDocMaker();
    if (done !== 'undo')
      openDocMaker({
        type:
          done === 'new' || picked.has('contract')
            ? 'contract'
            : [...picked][0],
        contactId,
        contact: result.contact || contact.value,
        conversationId,
        freightId: result.freight_id || freightId,
        messageId: done === 'new' ? messageId : null,
      });
  } catch (failed) {
    error.value = hubReason(failed);
  } finally {
    busy.value = false;
  }
};
const close = () => {
  if (!busy.value) closeMoveDialog();
};
</script>

<template>
  <RottaWindow
    ref="windowRef"
    label="Novo transporte"
    :width="640"
    :height="780"
    :min-width="380"
    :min-height="420"
    :pill-slot="1"
    flush
    @close="close"
  >
    <template #center>
      <p class="move-ask__bar">Transportes de {{ who }}</p>
    </template>

    <MoveAsk
      v-model:choice="choice"
      v-model:since="since"
      v-model:agreed="agreed"
      :who="who"
      :next="next"
      :info="info"
      :docs="docs"
      :picked="picked"
      :has-signed="hasSigned"
      :can-go="canGo"
      :busy="busy"
      :loading="loading"
      :error="error"
      @toggle="toggle"
      @run="run"
      @close="close"
    />
  </RottaWindow>
</template>

<style scoped>
.move-ask__bar {
  margin: 0;
  overflow: hidden;
  font-size: 0.875rem;
  font-weight: 650;
  text-overflow: ellipsis;
  white-space: nowrap;
}
</style>
