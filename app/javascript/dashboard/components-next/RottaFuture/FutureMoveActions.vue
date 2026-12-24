<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, ref } from 'vue';
import { useAlert } from 'dashboard/composables';
import SureButton from '../RottaPayments/SureButton.vue';
import {
  futureMove,
  futureMoveError,
  openFutureMove,
} from 'dashboard/composables/useFutureMove';

// Change the date, send now or leave the queue. What reaches the client or
// takes them out of the queue asks once more in the same button.
const props = defineProps({
  row: { type: Object, required: true },
  sample: { type: Boolean, default: false },
});
const busy = ref('');

const isSending = computed(() =>
  ['claimed', 'sending'].includes(props.row.status)
);
const canSend = computed(
  () => !isSending.value && ['active', 'failed'].includes(props.row.status)
);

const change = () => {
  if (props.sample) return;
  openFutureMove({
    conversationId: props.row.conversation_id,
    name: props.row.customer_name,
    row: props.row,
    suggestion: props.row.profile_date,
  });
};

const run = async (name, action, message) => {
  if (busy.value || props.sample) return;
  busy.value = name;
  try {
    await action(props.row.conversation_id);
    useAlert(message);
  } catch (error) {
    useAlert(futureMoveError(error));
  } finally {
    busy.value = '';
  }
};
const sendNow = () =>
  run(
    'send',
    futureMove.sendNow,
    'A mensagem sai em até 2 minutos, entre 7h e 21h.'
  );
const leave = () =>
  run('leave', futureMove.leave, 'O cliente saiu da Mudança futura.');
</script>

<template>
  <div class="fma">
    <button
      type="button"
      class="fin-btn"
      :disabled="isSending || Boolean(busy)"
      @click="change"
    >
      {{ row.date ? 'Mudar a data' : 'Marcar a data' }}
    </button>
    <SureButton
      v-if="canSend"
      label="Enviar agora"
      sure="Enviar mesmo?"
      :disabled="Boolean(busy)"
      @confirm="sendNow"
    />
    <SureButton
      label="Tirar da fila"
      sure="Tirar mesmo?"
      :disabled="isSending || Boolean(busy)"
      @confirm="leave"
    />
  </div>
</template>

<style scoped>
.fma {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem 0.25rem;
}

.fma :deep(.fin-btn) {
  padding-inline: 0.65rem;
  font-size: 0.78rem;
}

@media (pointer: coarse) {
  .fma :deep(.fin-btn) {
    min-height: 2.75rem;
  }
}
</style>
