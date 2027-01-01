<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, ref, watch } from 'vue';
import { useStore } from 'vuex';
import { useAlert } from 'dashboard/composables';
import RottaHubAPI from 'dashboard/api/rottaHub';
import { hubDayLabel, hubTimeLabel } from 'dashboard/helper/rottaHubTrail';

// The contract signed outside ClickSign (GOV.BR, paper). The chat shows the PDF
// the client sent back and what it carries; a person decides, and can undo.
const props = defineProps({
  contact: { type: Object, default: () => ({}) },
  doc: { type: Object, required: true },
  // Ready answers for the guide: nothing is read or saved.
  sample: { type: Object, default: null },
});

const WAYS = [
  ['gov', 'GOV.BR'],
  ['paper', 'Papel'],
  ['other', 'Outro jeito'],
];
const SIGNED_BY = {
  gov: 'Assinado pelo GOV.BR',
  paper: 'Assinado no papel',
  other: 'Assinado fora da ClickSign',
};
const PAPER_MARK = {
  gov: 'Assinatura do GOV.BR',
  digital: 'Assinatura digital',
};

const store = useStore();
const isOpen = ref(Boolean(props.sample));
const isLoading = ref(false);
const isSaving = ref(false);
const papers = ref(props.sample?.papers || []);
const picked = ref(props.sample?.papers[0].message_id || null);
const way = ref(props.sample ? 'gov' : '');
const failure = ref('');
const undoAsk = ref(false);

const outside = computed(() => props.doc.outside || null);
const canMark = computed(
  () =>
    !outside.value &&
    ['sent', 'viewed', 'expired', 'refused'].includes(props.doc.state)
);

const close = () => {
  isOpen.value = false;
  undoAsk.value = false;
  failure.value = '';
};
watch(() => [props.doc.envelope_id, props.doc.state].join(), close);

const pick = paper => {
  picked.value = picked.value === paper.message_id ? null : paper.message_id;
  if (picked.value && paper.signature === 'gov') way.value = 'gov';
};
const open = async () => {
  const { envelope_id: envelopeId } = props.doc;
  isOpen.value = true;
  failure.value = '';
  papers.value = [];
  picked.value = null;
  way.value = '';
  isLoading.value = true;
  try {
    const { data } = await RottaHubAPI.outsidePapers(
      props.contact.id,
      envelopeId
    );
    if (envelopeId !== props.doc.envelope_id) return;
    papers.value = data.papers || [];
    const signed = papers.value.find(paper => paper.signature);
    if (signed) pick(signed);
  } catch (error) {
    failure.value =
      'Não consegui procurar o PDF na conversa. Dá para marcar mesmo assim.';
  } finally {
    isLoading.value = false;
  }
};

const save = async (body, done) => {
  if (isSaving.value || props.sample) return;
  isSaving.value = true;
  failure.value = '';
  try {
    const { data } = await RottaHubAPI.outsideSignature(
      props.contact.id,
      props.doc.envelope_id,
      body
    );
    if (data.contact) store.dispatch('contacts/updateContact', data.contact);
    close();
    useAlert(done);
  } catch (error) {
    failure.value =
      error?.response?.data?.error || 'Não deu para salvar. Tente de novo.';
  } finally {
    isSaving.value = false;
  }
};
const mark = () =>
  way.value &&
  save(
    { op: 'mark', way: way.value, message_id: picked.value },
    'Contrato marcado como assinado.'
  );
const undo = () =>
  save({ op: 'undo' }, 'Marca desfeita. O contrato voltou a esperar.');
</script>

<template>
  <div v-if="outside" class="outs is-done">
    <p class="outs__by">
      <span class="i-lucide-badge-check size-4 shrink-0" aria-hidden="true" />
      <span>
        <strong>{{ SIGNED_BY[outside.way] || SIGNED_BY.other }}</strong>
        <small>
          Marcado por {{ outside.by || 'alguém da equipe' }} em
          {{ hubDayLabel(outside.at) }} às {{ hubTimeLabel(outside.at) }}
        </small>
      </span>
      <button
        v-if="!undoAsk"
        type="button"
        class="outs__link"
        @click="undoAsk = true"
      >
        Desfazer
      </button>
    </p>
    <template v-if="undoAsk">
      <p class="outs__text">
        O contrato volta a ficar sem assinatura. Os pagamentos já marcados
        continuam como estão.
      </p>
      <div class="outs__actions">
        <button type="button" class="outs__btn" @click="undoAsk = false">
          Manter
        </button>
        <button
          type="button"
          class="outs__btn is-danger"
          :disabled="isSaving"
          @click="undo"
        >
          Tirar a marca
        </button>
      </div>
    </template>
    <p v-if="failure" role="alert" class="outs__error">{{ failure }}</p>
  </div>

  <button
    v-else-if="canMark && !isOpen"
    type="button"
    class="outs__open"
    @click="open"
  >
    <span class="i-lucide-pen-line size-4" aria-hidden="true" />
    O cliente assinou por fora
  </button>

  <section v-else-if="canMark" class="outs" aria-label="Contrato assinado">
    <p class="outs__title">O cliente assinou fora da ClickSign?</p>
    <p class="outs__text">
      Confira o contrato antes. Ao marcar, a cobrança é liberada e o chat para
      de pedir a assinatura.
    </p>

    <p v-if="isLoading" class="outs__text" role="status">
      Procurando o PDF na conversa…
    </p>
    <ul v-else-if="papers.length" class="outs__papers">
      <li v-for="paper in papers" :key="paper.message_id">
        <button
          type="button"
          :aria-pressed="picked === paper.message_id"
          @click="pick(paper)"
        >
          <span
            class="size-4 shrink-0"
            :class="
              picked === paper.message_id
                ? 'i-lucide-circle-check'
                : 'i-lucide-circle'
            "
            aria-hidden="true"
          />
          <span class="outs__paper">
            <strong>{{ paper.name }}</strong>
            <small>
              Recebido em {{ hubDayLabel(paper.sent_at) }} às
              {{ hubTimeLabel(paper.sent_at) }}
            </small>
          </span>
          <span
            class="outs__mark"
            :class="{ 'is-good': Boolean(paper.signature) }"
          >
            {{ PAPER_MARK[paper.signature] || 'Sem assinatura digital' }}
          </span>
        </button>
      </li>
    </ul>
    <p v-else-if="!failure" class="outs__text">
      O cliente não mandou nenhum PDF depois que o contrato foi enviado.
    </p>

    <div class="outs__ways" role="radiogroup" aria-label="Como ele assinou">
      <button
        v-for="[key, label] in WAYS"
        :key="key"
        type="button"
        role="radio"
        :aria-checked="way === key"
        @click="way = key"
      >
        {{ label }}
      </button>
    </div>
    <p v-if="failure" role="alert" class="outs__error">{{ failure }}</p>
    <div class="outs__actions">
      <button type="button" class="outs__btn" @click="close">Voltar</button>
      <button
        type="button"
        class="outs__btn is-good"
        :disabled="!way || isSaving || isLoading"
        @click="mark"
      >
        {{ isSaving ? 'Salvando…' : 'Marcar como assinado' }}
      </button>
    </div>
  </section>
</template>

<style scoped>
.outs {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  padding: 0.875rem;
  @apply bg-n-solid-1;
  border-radius: 0.875rem;
  box-shadow: 0 0 0 0.5px rgb(var(--slate-12) / 0.14);
}

.outs p {
  margin: 0;
}

.outs__title {
  font-size: 0.875rem;
  font-weight: 650;
  @apply text-n-slate-12;
}

.outs__text {
  font-size: 0.8125rem;
  line-height: 1.45;
  @apply text-n-slate-11;
}

.outs__by {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  color: #22694a;
}

.outs__by > span:nth-child(2) {
  flex: 1 1 auto;
  min-width: 0;
}

.outs strong {
  display: block;
  font-size: 0.8125rem;
  font-weight: 600;
  @apply text-n-slate-12;
}

.outs small {
  display: block;
  font-size: 0.75rem;
  font-variant-numeric: tabular-nums;
  @apply text-n-slate-11;
}

.outs__papers {
  display: flex;
  flex-direction: column;
  gap: 0.375rem;
  padding: 0;
  margin: 0;
  list-style: none;
}

.outs__papers button {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem 0.625rem;
  align-items: center;
  width: 100%;
  min-height: 2.75rem;
  padding: 0.5rem 0.625rem;
  text-align: start;
  background: rgb(var(--slate-12) / 0.05);
  border: 0;
  border-radius: 0.75rem;
  @apply text-n-slate-11;
}

.outs__papers button[aria-pressed='true'] {
  color: #22694a;
  background: rgb(59 147 103 / 0.13);
}

.outs__paper {
  flex: 1 1 8rem;
  min-width: 0;
}

.outs__paper strong {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.outs__mark {
  padding: 0.2rem 0.55rem;
  font-size: 0.6875rem;
  font-weight: 600;
  @apply text-n-slate-11 bg-n-alpha-2;
  border-radius: 999px;
}

.outs__mark.is-good {
  color: #22694a;
  background: rgb(59 147 103 / 0.16);
}

.outs__ways {
  display: flex;
  gap: 0.25rem;
  padding: 0.1875rem;
  background: rgb(var(--slate-12) / 0.07);
  border-radius: 0.75rem;
}

.outs__ways button {
  flex: 1 1 0;
  min-height: 2.125rem;
  padding: 0.25rem 0.375rem;
  font-size: 0.8125rem;
  font-weight: 600;
  background: transparent;
  border: 0;
  border-radius: 0.5625rem;
  @apply text-n-slate-11;
}

.outs__ways button[aria-checked='true'] {
  @apply text-n-slate-12 bg-n-solid-1;
  box-shadow: 0 1px 3px rgb(0 0 0 / 0.16);
}

.outs__actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  justify-content: flex-end;
}

.outs__btn,
.outs__open {
  display: inline-flex;
  gap: 0.4rem;
  align-items: center;
  justify-content: center;
  min-height: 2.25rem;
  padding: 0.3rem 0.875rem;
  font-size: 0.8125rem;
  font-weight: 600;
  background: rgb(var(--slate-12) / 0.07);
  border: 0;
  border-radius: 999px;
  @apply text-n-slate-12;
  transition: transform 120ms cubic-bezier(0.23, 1, 0.32, 1);
}

.outs__open {
  width: 100%;
  min-height: 2.5rem;
  border-radius: 0.8rem;
}

.outs__btn:active:not(:disabled),
.outs__open:active {
  transform: scale(0.98);
}

.outs__btn:disabled {
  opacity: 0.5;
}

.outs__btn.is-good {
  color: #fff;
  background: linear-gradient(180deg, #41946c, #2f7a57);
}

.outs__btn.is-danger {
  color: #fff;
  background: linear-gradient(180deg, #c2544a, #a5443b);
}

.outs__link {
  flex: 0 0 auto;
  min-height: 2rem;
  padding: 0 0.5rem;
  font-size: 0.8125rem;
  font-weight: 600;
  background: transparent;
  border: 0;
  @apply text-n-slate-11;
}

.outs__error {
  font-size: 0.8125rem;
  color: #9a3f37;
}

.outs button:focus-visible,
.outs__open:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

:global(.dark .outs__by),
:global(.dark .outs__mark.is-good),
:global(.dark .outs__papers button[aria-pressed='true']) {
  color: #7fcaa3;
}

:global(.dark .outs__error) {
  color: #e59a92;
}
</style>
