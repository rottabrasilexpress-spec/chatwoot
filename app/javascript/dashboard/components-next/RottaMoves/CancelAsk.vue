<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import SureButton from 'dashboard/components-next/RottaPayments/SureButton.vue';
import { formatBRL } from 'dashboard/helper/rottaPayments';
import { brazilToday, CANCEL_REASONS } from 'dashboard/helper/moveCancel';

// What the window of "Cliente desistiu" shows (CancelDialog.vue runs it):
// first the reason, the money and everything that will happen; afterwards how
// it stands, the refund, the ready message and the way back.
const props = defineProps({
  who: { type: String, required: true },
  info: { type: Object, default: null },
  // The freight already canceled (canceledView), or null.
  canceled: { type: Object, default: null },
  message: { type: String, default: '' },
  busy: { type: String, default: '' },
  loading: { type: Boolean, default: false },
  error: { type: String, default: '' },
});
const emit = defineEmits([
  'cancel',
  'close',
  'reload',
  'refund',
  'reactivate',
  'write',
]);
const reason = defineModel('reason', { type: String, default: '' });
const detail = defineModel('detail', { type: String, default: '' });
const money = defineModel('money', { type: String, default: '' });
const archive = defineModel('archive', { type: Boolean, default: true });
const refundDay = defineModel('refundDay', { type: String, default: '' });

const advice = computed(() => props.info?.advice?.[reason.value] || null);
const ARTICLES = { 'ordem de serviço': 'a' };
const names = list => {
  const items = (list || []).map(name => `${ARTICLES[name] || 'o'} ${name}`);
  const last = items.pop();
  return items.length ? `${items.join(', ')} e ${last}` : last || '';
};
const choices = [
  { key: 'refund', name: 'Devolver ao cliente' },
  { key: 'keep', name: 'Ficar com o valor' },
];
const canCancel = computed(
  () =>
    Boolean(props.info && reason.value) &&
    !props.info.finished &&
    !props.busy &&
    (!props.info.received || Boolean(money.value))
);
</script>

<template>
  <div class="cancel-ask">
    <div class="cancel-ask__body" :aria-busy="loading || Boolean(busy)">
      <template v-if="canceled">
        <h2>{{ who }} desistiu da mudança</h2>
        <dl class="cancel-ask__state">
          <div>
            <dt>Motivo</dt>
            <dd>
              {{ canceled.reason }}
              <small v-if="canceled.detail">{{ canceled.detail }}</small>
            </dd>
          </div>
          <div>
            <dt>Cancelado</dt>
            <dd>
              {{ canceled.on }}
              <small v-if="canceled.by">por {{ canceled.by }}</small>
            </dd>
          </div>
          <div>
            <dt>Dinheiro</dt>
            <dd :class="{ 'is-wait': canceled.toRefund }">
              {{ canceled.money }}
            </dd>
          </div>
        </dl>

        <section v-if="canceled.choice === 'refund'" class="cancel-ask__refund">
          <template v-if="canceled.toRefund">
            <label>
              Dia em que devolveu
              <input
                v-model="refundDay"
                type="date"
                class="fin-input"
                :max="brazilToday()"
                :disabled="Boolean(busy)"
              />
            </label>
            <button
              type="button"
              class="fin-btn is-main"
              :disabled="Boolean(busy) || !refundDay"
              @click="emit('refund', refundDay)"
            >
              Já devolvi
            </button>
            <small> O chat só anota. O Pix é feito por você, no banco. </small>
          </template>
          <SureButton
            v-else
            label="Desfazer a devolução"
            sure="Desfazer mesmo?"
            :disabled="Boolean(busy)"
            @confirm="emit('refund', null)"
          />
        </section>

        <section v-if="message" class="cancel-ask__message">
          <h3>Mensagem para o cliente</h3>
          <p>{{ message.replaceAll('*', '') }}</p>
          <button
            type="button"
            class="fin-btn is-soft"
            :disabled="Boolean(busy)"
            @click="emit('write')"
          >
            <span
              class="i-lucide-text-cursor-input size-4"
              aria-hidden="true"
            />
            Pôr no campo de mensagem
          </button>
          <small>Nada sai sozinho: você confere e envia.</small>
        </section>
      </template>

      <template v-else>
        <h2>{{ who }} desistiu da mudança?</h2>
        <fieldset class="cancel-ask__reasons">
          <legend>Qual foi o motivo?</legend>
          <label
            v-for="item in CANCEL_REASONS"
            :key="item.key"
            :class="{ 'is-on': reason === item.key }"
          >
            <input
              v-model="reason"
              type="radio"
              name="cancel-reason"
              :value="item.key"
              :disabled="Boolean(busy)"
            />
            {{ item.name }}
          </label>
        </fieldset>
        <label class="cancel-ask__detail">
          Detalhe, se quiser
          <input
            v-model="detail"
            type="text"
            class="fin-input"
            maxlength="300"
            :disabled="Boolean(busy)"
          />
        </label>

        <section v-if="info?.received && reason" class="cancel-ask__money">
          <h3>{{ who }} já pagou {{ formatBRL(info.received) }}</h3>
          <p>{{ advice?.why }}</p>
          <div
            class="cancel-ask__choices"
            role="radiogroup"
            aria-label="O que fazer com o valor pago"
          >
            <button
              v-for="item in choices"
              :key="item.key"
              type="button"
              role="radio"
              :aria-checked="money === item.key"
              :class="{ 'is-on': money === item.key }"
              :disabled="Boolean(busy)"
              @click="money = item.key"
            >
              <strong>{{ item.name }}</strong>
              <small v-if="advice?.money === item.key">
                O que o contrato diz
              </small>
            </button>
          </div>
        </section>

        <section v-if="info" class="cancel-ask__what">
          <h3>O que vai acontecer</h3>
          <ul>
            <li>
              <span class="i-lucide-calendar-x-2" aria-hidden="true" />
              O frete sai das cobranças, dos lembretes e do Calendário. No hub
              ele fica em Cancelados.
            </li>
            <li v-if="info.waiting?.length">
              <span class="i-lucide-link-2-off" aria-hidden="true" />
              Na ClickSign, cancela {{ names(info.waiting) }}. O link que o
              cliente recebeu para de funcionar.
            </li>
            <li v-if="info.signed?.length">
              <span class="i-lucide-shield-check" aria-hidden="true" />
              Já assinado e guardado: {{ names(info.signed) }}.
            </li>
            <li>
              <span class="i-lucide-message-square-text" aria-hidden="true" />
              Nenhuma mensagem sai sozinha. Depois eu deixo uma pronta para você
              conferir.
            </li>
            <li v-if="info.driver" class="is-warn">
              <span class="i-lucide-truck" aria-hidden="true" />
              {{ info.driver }} está como motorista. Avise que não vai mais ter
              essa viagem.
            </li>
            <li v-if="info.another_move" class="is-warn">
              <span class="i-lucide-route" aria-hidden="true" />
              Este cliente tem outra mudança em andamento. As etiquetas da
              conversa continuam como estão.
            </li>
          </ul>
          <label v-if="!info.another_move" class="cancel-ask__archive">
            <input
              v-model="archive"
              type="checkbox"
              :disabled="Boolean(busy)"
            />
            Levar a conversa para Arquivados
          </label>
        </section>
        <p v-else-if="loading" class="cancel-ask__wait" role="status">
          Conferindo pagamentos e documentos…
        </p>
        <button
          v-else
          type="button"
          class="fin-btn is-soft"
          @click="emit('reload')"
        >
          Tentar de novo
        </button>
        <p v-if="info?.finished" class="cancel-ask__error" role="alert">
          Este frete já foi concluído. Para cancelar, reabra o frete no hub.
        </p>
      </template>

      <p v-if="error" class="cancel-ask__error" role="alert">{{ error }}</p>
    </div>

    <footer class="cancel-ask__foot">
      <button
        type="button"
        class="fin-btn"
        :disabled="Boolean(busy)"
        @click="emit('close')"
      >
        {{ canceled ? 'Fechar' : 'Voltar' }}
      </button>
      <SureButton
        v-if="canceled"
        label="Reativar frete"
        sure="Reativar mesmo?"
        icon="i-lucide-undo-2"
        :disabled="Boolean(busy) || Boolean(canceled.refundedOn)"
        @confirm="emit('reactivate')"
      />
      <button
        v-else
        type="button"
        class="fin-btn is-danger"
        :disabled="!canCancel"
        @click="emit('cancel')"
      >
        <span
          v-if="busy"
          class="i-lucide-loader-circle size-4 motion-safe:animate-spin"
          aria-hidden="true"
        />
        {{ busy ? 'Cancelando…' : 'Cancelar o frete' }}
      </button>
    </footer>
  </div>
</template>

<style scoped>
.cancel-ask {
  display: flex;
  flex-direction: column;
  height: 100%;
  min-height: 0;
}

/* The browser draws the round and square marks by this. */
.dark .cancel-ask {
  color-scheme: dark;
}

.cancel-ask__body {
  display: flex;
  flex: 1 1 auto;
  flex-direction: column;
  gap: 1.125rem;
  min-height: 0;
  padding: 1.125rem 1.25rem;
  overflow-y: auto;
  overscroll-behavior: contain;
  scrollbar-width: thin;
}

.cancel-ask h2 {
  margin: 0;
  font-size: 1.25rem;
  font-weight: 700;
  line-height: 1.25;
  letter-spacing: -0.02em;
}

.cancel-ask h3,
.cancel-ask legend {
  padding: 0;
  margin: 0;
  font-size: 0.875rem;
  font-weight: 650;
}

.cancel-ask p {
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.45;
  color: var(--f-ink-2);
}

.cancel-ask small {
  font-size: 0.75rem;
  font-weight: 400;
  color: var(--f-ink-2);
}

.cancel-ask__reasons {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(14rem, 1fr));
  gap: 0.5rem;
  min-width: 0;
  padding: 0;
  margin: 0;
  border: 0;
}

.cancel-ask__reasons legend {
  margin-bottom: 0.5rem;
}

.cancel-ask__reasons label {
  display: flex;
  gap: 0.625rem;
  align-items: center;
  min-height: 2.75rem;
  padding: 0.5rem 0.875rem;
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 550;
  cursor: pointer;
  background: var(--f-card);
  border-radius: 0.875rem;
  box-shadow: 0 0 0 1px var(--f-line);
}

.cancel-ask__reasons label.is-on {
  box-shadow: 0 0 0 2px var(--f-accent);
}

.cancel-ask input[type='radio'],
.cancel-ask input[type='checkbox'] {
  flex: 0 0 auto;
  width: 1.125rem;
  height: 1.125rem;
  margin: 0;
  accent-color: var(--f-accent);
}

.cancel-ask__detail {
  display: grid;
  gap: 0.375rem;
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 600;
}

.cancel-ask__money,
.cancel-ask__message,
.cancel-ask__refund {
  display: grid;
  gap: 0.625rem;
  padding: 0.875rem 1rem;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.cancel-ask__choices {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(11rem, 1fr));
  gap: 0.5rem;
}

.cancel-ask__choices button {
  display: grid;
  gap: 0.125rem;
  align-content: center;
  min-height: 3.25rem;
  padding: 0.5rem 0.875rem;
  text-align: start;
  background: var(--f-field);
  border: 0;
  border-radius: 0.75rem;
}

.cancel-ask__choices button.is-on {
  background: var(--f-accent-soft);
  box-shadow: 0 0 0 2px var(--f-accent);
}

.cancel-ask__choices strong {
  font-size: 0.875rem;
  font-weight: 650;
}

.cancel-ask__what {
  display: grid;
  gap: 0.75rem;
}

.cancel-ask__what ul {
  display: grid;
  gap: 0.625rem;
  padding: 0;
  margin: 0;
  list-style: none;
}

.cancel-ask__what li {
  display: flex;
  gap: 0.625rem;
  font-size: 0.8125rem;
  line-height: 1.45;
  color: var(--f-ink-2);
}

.cancel-ask__what li > span {
  flex: 0 0 auto;
  width: 1rem;
  height: 1rem;
  margin-top: 0.125rem;
  color: var(--f-sage);
}

.cancel-ask__what li.is-warn {
  padding: 0.625rem 0.75rem;
  font-weight: 550;
  color: var(--f-amber);
  background: var(--f-amber-soft);
  border-radius: 0.75rem;
}

.cancel-ask__what li.is-warn > span {
  color: inherit;
}

.cancel-ask__archive {
  display: flex;
  gap: 0.625rem;
  align-items: center;
  min-height: 2.25rem;
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 600;
}

.cancel-ask__state {
  display: grid;
  margin: 0;
  overflow: hidden;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.cancel-ask__state > div {
  display: flex;
  gap: 1rem;
  padding: 0.75rem 1rem;
  font-size: 0.8125rem;
}

.cancel-ask__state > div + div {
  border-top: 1px solid var(--f-line);
}

.cancel-ask__state dt {
  flex: 0 0 5.5rem;
  color: var(--f-ink-2);
}

.cancel-ask__state dd {
  min-width: 0;
  margin: 0;
  font-weight: 600;
  overflow-wrap: anywhere;
}

.cancel-ask__state dd.is-wait {
  color: var(--f-amber);
}

.cancel-ask__state small {
  display: block;
}

.cancel-ask__refund {
  grid-template-columns: 1fr auto;
  align-items: end;
}

.cancel-ask__refund label {
  display: grid;
  gap: 0.375rem;
  margin: 0;
  font-size: 0.8125rem;
  font-weight: 600;
}

.cancel-ask__refund small {
  grid-column: 1 / -1;
}

.cancel-ask__refund .fin-btn {
  min-height: 2.25rem;
}

.cancel-ask__message p {
  color: var(--f-ink);
  white-space: pre-wrap;
}

.cancel-ask__message .fin-btn {
  justify-self: start;
}

.cancel-ask p.cancel-ask__error {
  padding: 0.75rem 0.875rem;
  color: var(--f-brick);
  background: var(--f-brick-soft);
  border-radius: 0.875rem;
}

.cancel-ask__foot {
  display: flex;
  flex: 0 0 auto;
  gap: 0.625rem;
  justify-content: flex-end;
  padding: 0.75rem 1.25rem calc(0.75rem + env(safe-area-inset-bottom));
  background: var(--f-paper);
  border-top: 1px solid var(--f-line);
}

.cancel-ask__foot .fin-btn {
  min-height: 2.25rem;
}

.rotta-fin .fin-btn.is-danger {
  color: #fff;
  background: linear-gradient(180deg, #b95a50, #9c433a);
  box-shadow:
    inset 0 1px 0 rgb(255 255 255 / 0.2),
    0 1px 2px rgb(90 30 25 / 0.3);
}

@media (max-width: 40rem) {
  .cancel-ask__foot .fin-btn:last-child {
    flex: 1 1 auto;
  }

  .cancel-ask__foot .fin-btn,
  .cancel-ask__message .fin-btn,
  .cancel-ask__refund .fin-btn {
    min-height: 2.75rem;
  }
}
</style>
