<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, reactive, watch } from 'vue';
import PaymentReceipts from './PaymentReceipts.vue';
import SureButton from './SureButton.vue';
import {
  dayAndTime,
  dueText,
  formatBRL,
  logText,
  parseMoney,
  reviewText,
  shortDay,
  sourceText,
  today,
} from 'dashboard/helper/rottaPayments';

const props = defineProps({
  view: { type: Object, required: true },
  busy: { type: String, default: '' },
  scanning: { type: Boolean, default: false },
  // { sinal: [receipt] }, from the server.
  receipts: { type: Object, default: () => ({}) },
});
const emit = defineEmits([
  'save',
  'message',
  'write',
  'scan',
  'total',
  'receipt',
]);

// One small form at a time, under the parcel it changes.
const form = reactive({ stage: '', kind: '', amount: '', day: '', reason: '' });
const closeForm = () =>
  Object.assign(form, { stage: '', kind: '', amount: '', reason: '' });
const openForm = (stage, kind) => {
  const adjusted = Math.abs(stage.adjust?.amount || 0);
  const amounts = {
    part: stage.received || '',
    less: stage.adjust?.amount < 0 ? adjusted : '',
    more: stage.adjust?.amount > 0 ? adjusted : '',
  };
  Object.assign(form, {
    stage: stage.key,
    kind,
    amount: amounts[kind] ? formatBRL(amounts[kind]) : '',
    day: today(),
    reason: ['less', 'more'].includes(kind) ? stage.adjust?.reason || '' : '',
  });
};
// Something came in and something is missing: neither open nor paid.
const isPart = stage => !stage.paid && stage.received > 0;
const share = stage => `${Math.round((stage.received / stage.due) * 100)}%`;
const valueKind = stage => {
  if (!stage.adjust || stage.received) return 'part';
  return stage.adjust.amount < 0 ? 'less' : 'more';
};
watch(() => props.view.freight.id, closeForm);

const amount = computed(() => parseMoney(form.amount));
const canSave = computed(() => {
  if (props.busy) return false;
  if (form.kind === 'pay') return Boolean(form.day) && form.day <= today();
  if (form.kind === 'part') return amount.value !== null;
  return amount.value > 0 && Boolean(form.reason.trim());
});

const submit = stage => {
  if (!canSave.value) return;
  const base = { stage: stage.key };
  if (form.kind === 'pay') {
    // Today keeps the exact time; another day is recorded at noon.
    const paidAt =
      form.day === today() ? undefined : `${form.day}T12:00:00-03:00`;
    emit(
      'save',
      { ...base, op: 'mark', paid: true, paid_at: paidAt },
      `${stage.long} marcada como paga.`
    );
  } else if (form.kind === 'part') {
    emit(
      'save',
      { ...base, op: 'received', amount: amount.value },
      'Valor recebido registrado.'
    );
  } else {
    emit(
      'save',
      {
        ...base,
        op: 'adjust',
        amount: form.kind === 'less' ? -amount.value : amount.value,
        reason: form.reason.trim(),
      },
      'Valor da parcela ajustado.'
    );
  }
  closeForm();
};

const confirmReview = stage =>
  emit(
    'save',
    { op: 'mark', stage: stage.key, paid: true },
    `${stage.long} marcada como paga.`
  );
// The warning is about the total of the move, not about a payment.
const isTotal = stage => stage.review?.reason === 'valor_diferente';
const history = computed(() => [...props.view.log].reverse());
</script>

<template>
  <section class="fin-card" aria-labelledby="fin-timeline-title">
    <header class="fin-time__head">
      <h4 id="fin-timeline-title" class="fin-card__title">Pagamentos</h4>
      <button
        v-if="view.next"
        type="button"
        class="fin-btn is-soft"
        :disabled="scanning"
        title="A IA relê a conversa e os comprovantes agora"
        @click="emit('scan')"
      >
        <span
          class="size-3.5"
          :class="
            scanning
              ? 'i-lucide-loader-circle motion-safe:animate-spin'
              : 'i-lucide-sparkles'
          "
          aria-hidden="true"
        />
        {{ scanning ? 'Lendo a conversa' : 'Conferir conversa' }}
      </button>
    </header>

    <ol class="fin-time">
      <li
        v-for="stage in view.stages"
        :key="stage.key"
        class="fin-stop"
        :class="[
          `is-${stage.status}`,
          { 'is-next': view.next === stage, 'is-part': isPart(stage) },
        ]"
      >
        <span class="fin-stop__tile" aria-hidden="true">
          <span
            class="size-4"
            :class="stage.paid ? 'i-lucide-check' : stage.icon"
          />
        </span>
        <div class="fin-stop__body">
          <div class="fin-stop__line">
            <span class="fin-stop__name">
              {{ stage.long }}
              <small v-if="stage.isShare">{{ stage.percent }}%</small>
              <span v-if="isPart(stage)" class="fin-stop__tag">{{
                stage.key === 'sinal' ? 'Pago parcial' : 'Paga parcial'
              }}</span>
            </span>
            <strong class="fin-stop__amount">{{ formatBRL(stage.due) }}</strong>
          </div>

          <p v-if="stage.paid" class="fin-stop__note is-good">
            Pago{{ stage.paidAt ? ` em ${dayAndTime(stage.paidAt)}` : '' }}
          </p>
          <p v-else class="fin-stop__note">
            {{ dueText(stage) || 'Sem data marcada' }}
          </p>
          <p v-if="stage.paid" class="fin-stop__quiet">
            {{ sourceText(stage.source) }}
            <button
              v-if="stage.source?.message_id"
              type="button"
              class="fin-link"
              @click="emit('message', stage.source.message_id)"
            >
              Ver na conversa
            </button>
          </p>
          <div v-if="isPart(stage)" class="fin-part">
            <div class="fin-part__bar" aria-hidden="true">
              <i :style="{ width: share(stage) }" />
            </div>
            <dl>
              <div>
                <dt>Pago</dt>
                <dd class="is-in">{{ formatBRL(stage.received) }}</dd>
              </div>
              <div>
                <dt>Falta</dt>
                <dd class="is-missing">{{ formatBRL(stage.remaining) }}</dd>
              </div>
            </dl>
          </div>
          <PaymentReceipts
            v-if="receipts[stage.key]?.length"
            :receipts="receipts[stage.key]"
            @open="emit('receipt', $event, stage.long)"
          />
          <p v-if="stage.adjust" class="fin-stop__quiet">
            {{ stage.adjust.amount < 0 ? 'Desconto' : 'Acréscimo' }} de
            {{ formatBRL(Math.abs(stage.adjust.amount)) }}:
            {{ stage.adjust.reason }}
          </p>
          <p v-if="stage.promise && !stage.review" class="fin-stop__quiet">
            <span class="i-lucide-hand-coins size-3.5" aria-hidden="true" />
            Combinou pagar{{
              stage.promise.when ? ` em ${shortDay(stage.promise.when)}` : ''
            }}: “{{ stage.promise.text }}”
            <button
              type="button"
              class="fin-link"
              @click="emit('message', stage.promise.message_id)"
            >
              Ver na conversa
            </button>
          </p>

          <div v-if="stage.review" class="fin-review" role="status">
            <p class="fin-review__text">
              <span class="i-lucide-eye size-4" aria-hidden="true" />
              <span>
                <strong>{{ reviewText(stage.review) }}</strong>
                <span v-if="stage.review.quote">
                  “{{ stage.review.quote }}”
                </span>
                <span v-if="stage.review.amount">
                  {{
                    isTotal(stage)
                      ? `Cobrado: ${formatBRL(stage.review.amount)}. No hub: ${formatBRL(view.total)}.`
                      : `Valor: ${formatBRL(stage.review.amount)}.`
                  }}
                </span>
                <span class="fin-review__when">
                  {{ dayAndTime(stage.review.at) }}
                </span>
              </span>
            </p>
            <div class="fin-stop__actions">
              <button
                v-if="!isTotal(stage)"
                type="button"
                class="fin-btn is-good"
                :disabled="Boolean(busy)"
                @click="confirmReview(stage)"
              >
                Caiu, marcar paga
              </button>
              <button
                v-if="stage.review.message_id"
                type="button"
                class="fin-btn"
                @click="emit('message', stage.review.message_id)"
              >
                Ver na conversa
              </button>
              <button
                v-if="isTotal(stage) && stage.review.amount"
                type="button"
                class="fin-btn is-main"
                :disabled="Boolean(busy)"
                @click="emit('total', stage.review.amount)"
              >
                Mudar o total para {{ formatBRL(stage.review.amount) }}
              </button>
              <SureButton
                :label="
                  isTotal(stage)
                    ? 'O valor do hub está certo'
                    : 'Não é pagamento'
                "
                sure="Descartar aviso?"
                :disabled="Boolean(busy)"
                @confirm="
                  emit(
                    'save',
                    { op: 'dismiss', stage: stage.key },
                    'Aviso descartado.'
                  )
                "
              />
            </div>
          </div>

          <form
            v-if="form.stage === stage.key"
            class="fin-form"
            @submit.prevent="submit(stage)"
          >
            <label v-if="form.kind === 'pay'" class="fin-form__field">
              Dia em que o dinheiro caiu
              <input
                v-model="form.day"
                class="fin-input"
                type="date"
                :max="today()"
              />
            </label>
            <template v-else>
              <div
                class="fin-segments"
                role="group"
                aria-label="O que mudou no valor"
              >
                <button
                  type="button"
                  :class="{ 'is-on': form.kind === 'part' }"
                  :aria-pressed="form.kind === 'part'"
                  @click="openForm(stage, 'part')"
                >
                  Veio em parte
                </button>
                <button
                  type="button"
                  :class="{ 'is-on': form.kind === 'less' }"
                  :aria-pressed="form.kind === 'less'"
                  @click="openForm(stage, 'less')"
                >
                  Desconto
                </button>
                <button
                  type="button"
                  :class="{ 'is-on': form.kind === 'more' }"
                  :aria-pressed="form.kind === 'more'"
                  @click="openForm(stage, 'more')"
                >
                  Acréscimo
                </button>
              </div>
              <label class="fin-form__field">
                {{
                  form.kind === 'part'
                    ? 'Total já recebido desta parcela'
                    : 'Valor'
                }}
                <input
                  v-model="form.amount"
                  class="fin-input"
                  type="text"
                  inputmode="decimal"
                  placeholder="R$ 0,00"
                />
              </label>
              <label v-if="form.kind !== 'part'" class="fin-form__field">
                Motivo
                <input
                  v-model="form.reason"
                  class="fin-input"
                  type="text"
                  maxlength="120"
                  placeholder="Ex.: mesa danificada"
                />
              </label>
              <p v-if="form.kind !== 'part'" class="fin-stop__quiet">
                O ajuste vale no chat e nas mensagens. O contrato no hub não
                muda.
              </p>
            </template>
            <div class="fin-stop__actions">
              <button
                type="submit"
                class="fin-btn"
                :class="form.kind === 'pay' ? 'is-good' : 'is-main'"
                :disabled="!canSave"
              >
                {{
                  form.kind === 'pay'
                    ? `Confirmar ${formatBRL(isPart(stage) ? stage.remaining : stage.due)}`
                    : 'Salvar'
                }}
              </button>
              <button
                v-if="['less', 'more'].includes(form.kind) && stage.adjust"
                type="button"
                class="fin-btn"
                :disabled="Boolean(busy)"
                @click="
                  emit(
                    'save',
                    { op: 'adjust', stage: stage.key, amount: 0 },
                    'Ajuste removido.'
                  );
                  closeForm();
                "
              >
                Remover ajuste
              </button>
              <button type="button" class="fin-btn is-plain" @click="closeForm">
                Cancelar
              </button>
            </div>
          </form>

          <div v-else class="fin-stop__actions">
            <template v-if="stage.paid">
              <button
                type="button"
                class="fin-btn is-soft"
                @click="emit('write', 'recibo', stage.key)"
              >
                Escrever recibo
              </button>
              <SureButton
                label="Desfazer"
                sure="Voltar para pendente?"
                :disabled="Boolean(busy)"
                @confirm="
                  emit(
                    'save',
                    { op: 'mark', stage: stage.key, paid: false },
                    `${stage.long} voltou para pendente.`
                  )
                "
              />
            </template>
            <template v-else>
              <button
                v-if="!stage.review"
                type="button"
                class="fin-btn"
                :class="{ 'is-good': view.next === stage }"
                @click="openForm(stage, 'pay')"
              >
                {{
                  isPart(stage)
                    ? `Recebi os ${formatBRL(stage.remaining)}`
                    : 'Marcar como paga'
                }}
              </button>
              <button
                v-if="view.next === stage"
                type="button"
                class="fin-btn is-soft"
                @click="emit('write', 'cobranca', stage.key)"
              >
                Escrever cobrança
              </button>
              <button
                type="button"
                class="fin-btn is-plain"
                title="Recebido em parte, desconto ou acréscimo"
                @click="openForm(stage, valueKind(stage))"
              >
                Outro valor
              </button>
            </template>
          </div>
        </div>
      </li>
    </ol>

    <details v-if="history.length" class="fin-history">
      <summary>Histórico ({{ history.length }})</summary>
      <ul>
        <li v-for="(line, index) in history" :key="index">
          <span>{{ logText(line) }}</span>
          <small>
            {{ [line.by, dayAndTime(line.at)].filter(Boolean).join(', ') }}
          </small>
        </li>
      </ul>
    </details>
  </section>
</template>

<style scoped>
.fin-time__head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
  margin-bottom: 0.75rem;
}

.fin-time {
  padding: 0;
  margin: 0;
  list-style: none;
}

.fin-stop {
  position: relative;
  display: flex;
  gap: 0.75rem;
  padding-bottom: 1.125rem;
}

.fin-stop:last-child {
  padding-bottom: 0;
}

/* The road between two parcels turns solid green once the first is paid. */
.fin-stop:not(:last-child)::before {
  position: absolute;
  inset-block: 2.375rem 0.25rem;
  inset-inline-start: 0.9375rem;
  width: 2px;
  content: '';
  background: repeating-linear-gradient(
    to bottom,
    var(--f-ink-3) 0 3px,
    transparent 3px 7px
  );
  border-radius: 2px;
  opacity: 0.6;
}

.fin-stop.is-paid:not(:last-child)::before {
  background: #3b9067;
  opacity: 1;
}

.fin-stop__tile {
  position: relative;
  display: grid;
  flex: 0 0 auto;
  width: 2rem;
  height: 2rem;
  place-items: center;
  color: var(--f-ink-2);
  background: var(--f-field);
  border-radius: 0.6rem;
}

.fin-stop.is-next .fin-stop__tile {
  color: #fff;
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #c57a50),
    var(--rotta-accent-bottom, #a45730)
  );
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.25);
}

.fin-stop.is-paid .fin-stop__tile {
  color: #fff;
  background: var(--f-sage-fill);
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.25);
}

.fin-stop.is-review .fin-stop__tile {
  color: #fff;
  background: var(--f-amber-fill);
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.25);
}

.fin-stop__body {
  flex: 1 1 auto;
  min-width: 0;
}

.fin-stop__line {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  justify-content: space-between;
  gap: 0 0.75rem;
}

.fin-stop__name {
  font-size: 0.875rem;
  font-weight: 600;
}

.fin-stop__name small {
  margin-inline-start: 0.125rem;
  font-size: 0.75rem;
  font-weight: 500;
  color: var(--f-ink-3);
}

.fin-stop__amount {
  font-size: 0.9375rem;
  font-weight: 650;
}

.fin-stop__note,
.fin-stop__quiet {
  margin: 0.125rem 0 0;
  font-size: 0.75rem;
  line-height: 1.45;
  color: var(--f-ink-2);
}

.fin-stop__quiet > span[class^='i-'] {
  display: inline-block;
  margin-inline-end: 0.125rem;
  vertical-align: -0.15rem;
}

.fin-stop__tag {
  display: inline-block;
  padding: 0.125rem 0.5rem;
  margin-inline-start: 0.375rem;
  font-size: 0.6875rem;
  font-weight: 650;
  color: var(--f-amber);
  white-space: nowrap;
  background: var(--f-amber-soft);
  border-radius: 999px;
}

.fin-part {
  max-width: 24rem;
  padding: 0.625rem 0.75rem;
  margin-top: 0.5rem;
  background: var(--f-field);
  border-radius: 0.75rem;
}

.fin-part__bar {
  height: 0.375rem;
  overflow: hidden;
  background: var(--f-line);
  border-radius: 999px;
}

.fin-part__bar i {
  display: block;
  height: 100%;
  background: #3b9067;
  border-radius: inherit;
}

.fin-part dl {
  display: flex;
  gap: 1rem;
  justify-content: space-between;
  margin: 0.5rem 0 0;
}

.fin-part dl > div:last-child {
  text-align: end;
}

.fin-part dt {
  font-size: 0.6875rem;
  color: var(--f-ink-2);
}

.fin-part dd {
  margin: 0;
  font-size: 0.9375rem;
  font-weight: 650;
}

.fin-part dd.is-missing {
  color: var(--f-amber);
}

.fin-part dd.is-in {
  color: var(--f-sage);
}

.fin-stop__note.is-good {
  font-weight: 600;
  color: var(--f-sage);
}

.fin-stop.is-late .fin-stop__note {
  font-weight: 600;
  color: var(--f-brick);
}

.fin-stop.is-today .fin-stop__note {
  font-weight: 600;
  color: var(--f-amber);
}

.fin-stop__actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
  margin-top: 0.5rem;
}

.fin-link {
  padding: 0;
  font-size: inherit;
  line-height: inherit;
  font-weight: 600;
  color: var(--f-accent);
  background: none;
  border: 0;
}

.fin-link:hover {
  text-decoration: underline;
}

.fin-review {
  padding: 0.625rem 0.75rem;
  margin-top: 0.5rem;
  background: var(--f-amber-soft);
  border-radius: 0.75rem;
}

.fin-review__text {
  display: flex;
  gap: 0.5rem;
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.4;
  overflow-wrap: anywhere;
}

.fin-review__text > span:first-child {
  flex: 0 0 auto;
  margin-top: 0.1rem;
  color: var(--f-amber);
}

.fin-review__text strong {
  display: block;
}

.fin-review__when {
  display: block;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.fin-form {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  max-width: 24rem;
  padding: 0.75rem;
  margin-top: 0.5rem;
  background: var(--f-field);
  border-radius: 0.75rem;
}

.fin-form__field {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-ink-2);
}

.fin-form .fin-stop__actions,
.fin-form .fin-stop__quiet {
  margin-top: 0;
}

.fin-history {
  padding-top: 0.625rem;
  margin-top: 0.875rem;
  border-top: 1px solid var(--f-line);
}

.fin-history summary {
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-ink-2);
  cursor: pointer;
}

.fin-history ul {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  padding: 0;
  margin: 0.625rem 0 0;
  list-style: none;
}

.fin-history li {
  font-size: 0.75rem;
  line-height: 1.4;
}

.fin-history small {
  display: block;
  font-size: 0.6875rem;
  color: var(--f-ink-3);
}
</style>
