<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onBeforeUnmount, ref, watch } from 'vue';
import { useAlert } from 'dashboard/composables';
import { formatBRL } from 'dashboard/helper/rottaPayments';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { runPaymentJob } from 'dashboard/composables/usePaymentActions';

// The message for this client and this parcel. The AI writes the human part;
// amounts, Pix key and the board always come from the system.
const props = defineProps({
  view: { type: Object, required: true },
  contactId: { type: Number, required: true },
  conversationId: { type: [Number, String], default: null },
  isConversationOpen: { type: Boolean, default: false },
});
const emit = defineEmits(['insert', 'openConversation']);

const KINDS = [
  { key: 'cobranca', label: 'Cobrança' },
  { key: 'lembrete', label: 'Lembrete' },
  { key: 'recibo', label: 'Recibo' },
  { key: 'resumo', label: 'Extrato' },
];
const TONES = [
  { key: 'cordial', label: 'Cordial' },
  { key: 'direto', label: 'Direto' },
  { key: 'firme', label: 'Firme' },
];
const HINTS = {
  cobranca: 'Pede a parcela da etapa, com o quadro de pagamentos e o Pix.',
  lembrete: 'Mensagem curta para quem ainda não pagou, com o Pix.',
  recibo: 'Agradece e confirma o valor que já caiu.',
  resumo: 'Mostra o que foi pago e o que falta.',
};

// The board of the message uses the hub total: with two totals around, a
// person settles which one is right before charging.
const otherTotal = computed(() => {
  const review = props.view.review?.review;
  return review?.reason === 'valor_diferente' ? review.amount : 0;
});

const kind = ref('cobranca');
const stageKey = ref('');
const tone = ref('cordial');
const instruction = ref('');
const text = ref('');
const writing = ref(false);
const readyMade = ref(false);
let request = 0;

const stages = computed(() => {
  if (kind.value === 'resumo') return [];
  return props.view.stages.filter(stage =>
    kind.value === 'recibo' ? stage.received > 0 : !stage.paid
  );
});
const stage = computed(
  () =>
    stages.value.find(item => item.key === stageKey.value) ||
    (kind.value === 'recibo'
      ? stages.value[stages.value.length - 1]
      : stages.value[0]) ||
    null
);
const canWrite = computed(() => kind.value === 'resumo' || stage.value);
const emptyText = computed(() =>
  kind.value === 'recibo'
    ? 'Nenhuma parcela foi paga ainda.'
    : 'Todas as parcelas já foram pagas.'
);

const reset = () => {
  request += 1;
  writing.value = false;
  text.value = '';
  readyMade.value = false;
};
const pickKind = value => {
  if (kind.value === value) return;
  kind.value = value;
  stageKey.value = '';
  reset();
};
const pickStage = value => {
  stageKey.value = value;
  reset();
};

const write = async () => {
  if (writing.value || !canWrite.value) return;
  request += 1;
  const mine = request;
  writing.value = true;
  try {
    const result = await runPaymentJob(
      () =>
        RottaHubAPI.paymentText(props.contactId, {
          freight_id: props.view.freight.id,
          conversation_id: props.conversationId,
          kind: kind.value,
          stage: stage.value?.key,
          tone: tone.value,
          instruction: instruction.value,
        }),
      () => mine === request
    );
    if (mine !== request || !result) return;
    text.value = result.text;
    readyMade.value = !result.ai;
  } catch (error) {
    if (mine === request)
      useAlert(
        error?.response?.data?.error ||
          error?.message ||
          'Não foi possível escrever a mensagem agora.'
      );
  } finally {
    if (mine === request) writing.value = false;
  }
};

const copy = async () => {
  await copyTextToClipboard(text.value);
  useAlert('Mensagem copiada.');
};

// From the timeline: "Escrever cobrança" and "Escrever recibo".
const start = (nextKind, nextStage) => {
  kind.value = nextKind;
  stageKey.value = nextStage;
  reset();
  write();
};

const initialKind = () => {
  kind.value = props.view.next ? 'cobranca' : 'recibo';
  stageKey.value = '';
  instruction.value = '';
  reset();
};
watch(() => [props.contactId, props.view.freight.id].join(), initialKind, {
  immediate: true,
});
// Paid or adjusted meanwhile: the text on screen may show an old amount.
watch(
  () => `${props.view.received}|${props.view.total}|${props.view.paidCount}`,
  reset
);
onBeforeUnmount(reset);
defineExpose({ start });
</script>

<template>
  <section class="fin-card fin-msg" aria-labelledby="fin-msg-title">
    <h4 id="fin-msg-title" class="fin-card__title">Mensagem para o cliente</h4>
    <div class="fin-segments" role="group" aria-label="Tipo de mensagem">
      <button
        v-for="item in KINDS"
        :key="item.key"
        type="button"
        :class="{ 'is-on': kind === item.key }"
        :aria-pressed="kind === item.key"
        @click="pickKind(item.key)"
      >
        {{ item.label }}
      </button>
    </div>
    <p class="fin-msg__hint">{{ HINTS[kind] }}</p>

    <p v-if="!canWrite" class="fin-msg__empty">{{ emptyText }}</p>
    <template v-else>
      <div v-if="stages.length > 1" class="fin-msg__row">
        <span>Parcela</span>
        <div class="fin-segments" role="group" aria-label="Parcela">
          <button
            v-for="item in stages"
            :key="item.key"
            type="button"
            :class="{ 'is-on': stage?.key === item.key }"
            :aria-pressed="stage?.key === item.key"
            @click="pickStage(item.key)"
          >
            {{ item.name }}
          </button>
        </div>
      </div>
      <div class="fin-msg__row">
        <span>Tom</span>
        <div class="fin-segments" role="group" aria-label="Tom da mensagem">
          <button
            v-for="item in TONES"
            :key="item.key"
            type="button"
            :class="{ 'is-on': tone === item.key }"
            :aria-pressed="tone === item.key"
            @click="tone = item.key"
          >
            {{ item.label }}
          </button>
        </div>
      </div>
      <input
        v-model="instruction"
        class="fin-input"
        type="text"
        maxlength="300"
        aria-label="Orientação para a IA"
        placeholder="Quer que a IA diga algo mais? Ex.: ele pediu para pagar à tarde"
        @keydown.enter.prevent="write"
      />

      <div class="fin-msg__paper" :class="{ 'is-writing': writing }">
        <textarea
          v-if="text"
          v-model="text"
          class="fin-input"
          rows="11"
          aria-label="Mensagem pronta para conferir"
          :disabled="writing"
        />
        <p v-else class="fin-msg__blank">
          <span
            class="size-5"
            :class="writing ? 'i-lucide-pen-line' : 'i-lucide-sparkles'"
            aria-hidden="true"
          />
          {{
            writing
              ? 'Lendo a conversa e escrevendo'
              : 'A IA lê a conversa e escreve para este cliente. Você confere antes de enviar.'
          }}
        </p>
      </div>
      <p v-if="otherTotal && kind !== 'recibo'" class="fin-msg__warn">
        <span class="i-lucide-eye size-4" aria-hidden="true" />
        Confira o total antes de mandar: a última cobrança dizia
        {{ formatBRL(otherTotal) }}, e esta usa {{ formatBRL(view.total) }}, o
        valor do hub.
      </p>
      <p v-if="readyMade && text" class="fin-msg__hint">
        A IA não respondeu agora: este é o texto padrão da etapa.
      </p>

      <div class="fin-msg__actions">
        <button
          type="button"
          class="fin-btn"
          :class="{ 'is-main': !text }"
          :disabled="writing"
          @click="write"
        >
          <span
            class="size-3.5"
            :class="
              writing
                ? 'i-lucide-loader-circle motion-safe:animate-spin'
                : 'i-lucide-sparkles'
            "
            aria-hidden="true"
          />
          {{ text ? 'Escrever outra' : 'Escrever com IA' }}
        </button>
        <template v-if="text && !writing">
          <button type="button" class="fin-btn" @click="copy">
            <span class="i-lucide-copy size-3.5" aria-hidden="true" />
            Copiar
          </button>
          <button
            v-if="isConversationOpen"
            type="button"
            class="fin-btn is-main"
            @click="emit('insert', text)"
          >
            Pôr no campo de mensagem
          </button>
          <button
            v-else-if="conversationId"
            type="button"
            class="fin-btn is-main"
            @click="emit('openConversation')"
          >
            Abrir a conversa
          </button>
        </template>
      </div>
    </template>
  </section>
</template>

<style scoped>
.fin-msg__warn {
  padding: 0.625rem 0.75rem;
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.45;
  color: var(--f-ink);
  background: rgb(201 139 34 / 0.16);
  border-radius: 0.75rem;
}

.fin-msg__warn > span {
  margin-inline-end: 0.25rem;
  color: var(--f-amber);
  vertical-align: -0.1875rem;
}

.fin-msg {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
}

.fin-msg__hint,
.fin-msg__empty {
  margin: 0;
  font-size: 0.75rem;
  line-height: 1.4;
  color: var(--f-ink-2);
}

.fin-msg__row {
  display: grid;
  grid-template-columns: 3.5rem minmax(0, 1fr);
  align-items: center;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-ink-2);
}

.fin-msg__blank {
  display: flex;
  flex-direction: column;
  align-items: center;
  justify-content: center;
  gap: 0.5rem;
  min-height: 7.5rem;
  padding: 1rem 1.25rem;
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.45;
  color: var(--f-ink-2);
  text-align: center;
  background: var(--f-field);
  border-radius: 0.75rem;
}

.fin-msg__blank > span {
  color: var(--f-accent);
}

.fin-msg__paper {
  transition: opacity 200ms ease;
}

.fin-msg__paper.is-writing {
  opacity: 0.65;
}

.fin-msg__actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
}

.fin-msg__actions .is-main:last-child {
  margin-inline-start: auto;
}
</style>
