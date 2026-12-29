<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, nextTick, onBeforeUnmount, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import { useStore } from 'vuex';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { useAlert } from 'dashboard/composables';
import { frontendURL } from 'dashboard/helper/URLHelper';
import RottaHubAPI from 'dashboard/api/rottaHub';
import Avatar from 'next/avatar/Avatar.vue';
import PaymentTotal from './PaymentTotal.vue';
import PaymentMeter from './PaymentMeter.vue';
import PaymentTimeline from './PaymentTimeline.vue';
import ReceiptWindow from './ReceiptWindow.vue';
import PaymentMessages from './PaymentMessages.vue';
import PaymentCosts from './PaymentCosts.vue';
import PaymentOverview from './PaymentOverview.vue';
import {
  LARGE_WINDOW,
  RESIZE_EDGES,
  useFloatingWindow,
} from 'dashboard/composables/useFloatingWindow';
import {
  runPaymentJob,
  usePaymentActions,
} from 'dashboard/composables/usePaymentActions';
import {
  closePayments,
  currentPaymentFreight,
  dueText,
  formatBRL,
  hasPayments,
  parseMoney,
  paymentView,
  paymentWindow,
  shortDay,
  STAGE_META,
} from 'dashboard/helper/rottaPayments';
import { freightProfile } from 'dashboard/helper/rottaHubTrail';
import { canceledView, openCancelDialog } from 'dashboard/helper/moveCancel';

// The client's Financeiro as a second app window over the conversation,
// which stays usable underneath.
const store = useStore();
const router = useRouter();
const {
  bringToFront,
  dragging,
  filled,
  isSmallScreen,
  maximized,
  startGesture,
  toggleMaximize,
  windowStyle,
} = useFloatingWindow({
  ...LARGE_WINDOW,
  minWidth: 440,
  minHeight: 420,
});

const contactById = id => store.getters['contacts/getContact'](id) || null;
const contact = computed(() => contactById(paymentWindow.contactId) || {});
const freights = computed(() =>
  (contact.value.custom_attributes?.rotta_hub?.freights || []).filter(
    item => hasPayments(item) || canceledView(item)
  )
);
const freight = computed(
  () =>
    freights.value.find(item => item.id === paymentWindow.freightId) ||
    currentPaymentFreight(freights.value) ||
    freights.value[0] ||
    null
);
// The client gave up on this freight: nothing to charge, only how it stands.
const canceled = computed(() => canceledView(freight.value));
const askCancel = () =>
  openCancelDialog({
    contact: contact.value,
    conversationId: paymentWindow.conversationId,
    freightId: freight.value.id,
  });
const target = computed(() => ({
  contactId: paymentWindow.contactId,
  freightId: freight.value?.id || null,
}));
const isClient = computed(() => paymentWindow.view === 'client');

// Outside the conversation (calendar, notices) nobody has loaded this client
// yet; what is already on screen stays while the newest payments come.
const loadingContact = ref(false);
const contactFailed = ref(false);
const loadContact = async () => {
  const id = paymentWindow.contactId;
  if (!id) return;
  loadingContact.value = true;
  contactFailed.value = false;
  try {
    await store.dispatch('contacts/show', { id });
  } catch {
    if (paymentWindow.contactId === id) contactFailed.value = true;
  } finally {
    if (paymentWindow.contactId === id) loadingContact.value = false;
  }
};
watch(() => paymentWindow.contactId, loadContact, { immediate: true });

const { busy, finance, financeError, load, save } = usePaymentActions(target);

// The driver's value reaches the hub some seconds after it is saved.
const HUB_READS_MS = 6000;
let laterTimer = null;
const loadLater = () => {
  clearTimeout(laterTimer);
  laterTimer = setTimeout(() => load({ quiet: true }), HUB_READS_MS);
};
onBeforeUnmount(() => clearTimeout(laterTimer));
// The conversation on screen has the newest dates; opened from somewhere else,
// they come with the payments.
const schedule = computed(
  () =>
    store.getters.getConversationById?.(paymentWindow.conversationId)
      ?.rotta_pickup ||
    finance.value?.pickup ||
    null
);
const view = computed(() =>
  paymentView(contact.value, freight.value, new Date(), schedule.value)
);
watch(() => `${target.value.contactId}|${target.value.freightId}`, load, {
  immediate: true,
});

// A receipt the AI has just read brings its picture along.
watch(
  () => contact.value.custom_attributes?.rotta_payments?.updated_at,
  (now, before) => {
    if (before && now !== before) load({ quiet: true });
  }
);
const openReceipt = ref(null);
const showReceipt = (receipt, stage) => {
  openReceipt.value = { receipt, stage };
};
watch(
  () => target.value.contactId,
  () => {
    openReceipt.value = null;
  }
);

const isConversationOpen = computed(
  () =>
    Boolean(paymentWindow.conversationId) &&
    Number(store.getters.getSelectedChat?.id) ===
      Number(paymentWindow.conversationId)
);
const openConversation = async () => {
  const accountId = store.getters.getCurrentAccountId;
  await router.push(
    frontendURL(
      `accounts/${accountId}/conversations/${paymentWindow.conversationId}`
    )
  );
};

const minimize = () => {
  paymentWindow.minimized = true;
};
const restore = () => {
  paymentWindow.minimized = false;
};

const showMessage = messageId => {
  if (!isConversationOpen.value) {
    openConversation();
    useAlert('Abri a conversa. Clique de novo para ir até a mensagem.');
    return;
  }
  if (isSmallScreen.value) minimize();
  nextTick(() => emitter.emit(BUS_EVENTS.SCROLL_TO_MESSAGE, { messageId }));
};

// Goes to the message field as a draft: sending is always the agent's click.
const insertMessage = text => {
  emitter.emit(BUS_EVENTS.INSERT_CONVERSATION_AI_BRIEF_DRAFT, {
    conversationId: paymentWindow.conversationId,
    text,
    onInserted: () => {
      useAlert('Mensagem no campo de texto. Confira e envie.');
      minimize();
    },
  });
};

// The form that changes the total, open over the parcels.
const totalForm = ref(null);
const editTotal = amount => {
  totalForm.value = { amount: Number(amount) || view.value.total };
};
watch(
  () => view.value?.freight.id,
  () => {
    totalForm.value = null;
  }
);
// The profile has another value, typed by the team: one click brings it here.
const profileTotal = computed(() => {
  const typed = parseMoney(
    freightProfile(contact.value, freight.value?.id).budget_value
  );
  const isOther =
    view.value?.next && typed > 0 && Math.abs(typed - view.value.total) >= 0.01;
  return isOther ? typed : null;
});
const saveTotal = async payload => {
  const saved = await save(
    { op: 'total', ...payload },
    'Novo total salvo no chat e no hub.'
  );
  if (saved) totalForm.value = null;
};

const messages = ref(null);
const writeMessage = (kind, stage) => {
  messages.value?.start(kind, stage);
  messages.value?.$el?.scrollIntoView({ block: 'nearest', behavior: 'smooth' });
};

const scanning = ref(false);
const scan = async () => {
  if (scanning.value) return;
  const { contactId } = target.value;
  scanning.value = true;
  try {
    const result = await runPaymentJob(
      () =>
        RottaHubAPI.paymentScan(contactId, {
          conversation_id: paymentWindow.conversationId,
        }),
      () => paymentWindow.open && paymentWindow.contactId === contactId
    );
    if (!result) return;
    const marked = (result.marked || []).map(key => STAGE_META[key].name);
    const toCheck = (result.stages || []).filter(stage => stage.review).length;
    if (marked.length) useAlert(`A IA marcou como pago: ${marked.join(', ')}.`);
    else if (toCheck) useAlert('Há um pagamento para você conferir.');
    else useAlert('Nenhum pagamento novo na conversa.');
    load();
  } catch (error) {
    useAlert(
      error?.response?.data?.error ||
        error?.message ||
        'Não foi possível conferir a conversa agora.'
    );
  } finally {
    scanning.value = false;
  }
};

const openRow = async row => {
  const known = contactById(row.contact.id);
  if (!known?.custom_attributes?.rotta_hub) {
    await store.dispatch('contacts/show', { id: row.contact.id });
  }
  Object.assign(paymentWindow, {
    view: 'client',
    contactId: row.contact.id,
    conversationId: row.conversation_id,
    freightId: row.view?.freight?.id || row.canceled?.id || null,
  });
};

const firstName = computed(
  () => String(contact.value.name || 'Cliente').split(' ')[0]
);
const pillText = computed(() => {
  if (isClient.value && canceled.value) return `${firstName.value} desistiu`;
  return isClient.value && view.value
    ? `${firstName.value}, ${view.value.next ? `falta ${formatBRL(view.value.remaining)}` : 'tudo pago'}`
    : 'Financeiro';
});
const freightLabel = item =>
  item.collection_date
    ? `Coleta ${shortDay(item.collection_date)}`
    : `Frete ${item.code}`;
</script>

<template>
  <Teleport to="body">
    <Transition name="fin-window">
      <section
        v-show="!paymentWindow.minimized"
        class="rotta-fin fin-window"
        :class="{ 'is-filled': filled, 'is-dragging': dragging }"
        :style="windowStyle"
        role="dialog"
        aria-label="Financeiro"
        @pointerdown.capture="bringToFront"
        @keydown.esc.stop="minimize"
      >
        <header
          class="fin-window__bar"
          @pointerdown="startGesture('move', $event)"
          @dblclick="toggleMaximize"
        >
          <div class="fin-window__lights">
            <button
              type="button"
              class="is-close"
              aria-label="Fechar o Financeiro"
              title="Fechar"
              @click="closePayments"
            >
              <span class="i-lucide-x" aria-hidden="true" />
            </button>
            <button
              type="button"
              class="is-min"
              aria-label="Minimizar o Financeiro"
              title="Minimizar"
              @click="minimize"
            >
              <span class="i-lucide-minus" aria-hidden="true" />
            </button>
            <button
              v-if="!isSmallScreen"
              type="button"
              class="is-max"
              :aria-label="maximized ? 'Restaurar tamanho' : 'Maximizar'"
              :title="maximized ? 'Restaurar' : 'Maximizar'"
              @click="toggleMaximize"
            >
              <span
                :class="
                  maximized ? 'i-lucide-minimize-2' : 'i-lucide-maximize-2'
                "
                aria-hidden="true"
              />
            </button>
          </div>
          <p class="fin-window__title">Financeiro</p>
          <div class="fin-segments fin-window__views" role="group">
            <button
              type="button"
              :class="{ 'is-on': isClient }"
              :aria-pressed="isClient"
              :disabled="!paymentWindow.contactId"
              @click="paymentWindow.view = 'client'"
            >
              {{ paymentWindow.contactId ? firstName : 'Cliente' }}
            </button>
            <button
              type="button"
              :class="{ 'is-on': !isClient }"
              :aria-pressed="!isClient"
              @click="paymentWindow.view = 'all'"
            >
              Todos
            </button>
          </div>
        </header>

        <div class="fin-window__body">
          <PaymentOverview
            v-if="!isClient"
            :live-contact="contactById"
            @open="openRow"
          />
          <section v-else-if="canceled" class="fin-gone">
            <Avatar
              :name="contact.name"
              :src="contact.thumbnail"
              :size="48"
              rounded-full
            />
            <h3>{{ contact.name }} desistiu da mudança</h3>
            <p>
              {{ canceled.reason
              }}{{ canceled.on ? `, em ${canceled.on}` : '' }}. Este frete saiu
              das cobranças.
            </p>
            <strong :class="{ 'is-wait': canceled.toRefund }">
              {{ canceled.money }}
            </strong>
            <button type="button" class="fin-btn is-main" @click="askCancel">
              {{
                canceled.toRefund ? 'Anotar a devolução' : 'Ver o cancelamento'
              }}
            </button>
            <div
              v-if="freights.length > 1"
              class="fin-segments"
              role="group"
              aria-label="Frete"
            >
              <button
                v-for="item in freights"
                :key="item.id"
                type="button"
                :class="{ 'is-on': item.id === freight.id }"
                :aria-pressed="item.id === freight.id"
                @click="paymentWindow.freightId = item.id"
              >
                {{ freightLabel(item) }}
              </button>
            </div>
          </section>
          <template v-else-if="view">
            <section class="fin-hero">
              <div class="fin-hero__who">
                <Avatar
                  :name="contact.name"
                  :src="contact.thumbnail"
                  :size="40"
                  rounded-full
                />
                <div class="min-w-0">
                  <h3>{{ contact.name }}</h3>
                  <p>
                    Coleta {{ shortDay(view.days.coleta) || '—' }}, entrega
                    {{ shortDay(view.days.entrega) || '—' }}
                  </p>
                </div>
              </div>
              <div
                v-if="freights.length > 1"
                class="fin-segments"
                role="group"
                aria-label="Frete"
              >
                <button
                  v-for="item in freights"
                  :key="item.id"
                  type="button"
                  :class="{ 'is-on': item.id === view.freight.id }"
                  :aria-pressed="item.id === view.freight.id"
                  @click="paymentWindow.freightId = item.id"
                >
                  {{ freightLabel(item) }}
                </button>
              </div>
              <div class="fin-hero__money">
                <p>
                  <small>{{ view.next ? 'Falta receber' : 'Recebido' }}</small>
                  <strong :class="{ 'is-good': !view.next }">
                    {{ formatBRL(view.next ? view.remaining : view.received) }}
                  </strong>
                </p>
                <p v-if="view.next" class="fin-hero__side">
                  <small>Recebido</small>
                  <span>{{ formatBRL(view.received) }}</span>
                </p>
                <p v-if="view.next" class="fin-hero__side">
                  <small>Valor total</small>
                  <span class="fin-hero__total">
                    {{ formatBRL(view.total) }}
                    <button
                      type="button"
                      class="fin-btn is-soft"
                      :aria-expanded="Boolean(totalForm)"
                      @click="totalForm ? (totalForm = null) : editTotal()"
                    >
                      <span
                        class="i-lucide-pencil size-3.5"
                        aria-hidden="true"
                      />
                      Alterar
                    </button>
                  </span>
                </p>
                <p v-if="view.next" class="fin-hero__side">
                  <small>Próxima</small>
                  <span>{{ view.next.name }}. {{ dueText(view.next) }}</span>
                </p>
              </div>
              <p v-if="profileTotal && !totalForm" class="fin-hero__profile">
                <span class="i-lucide-info size-4" aria-hidden="true" />
                <span>No perfil está {{ formatBRL(profileTotal) }}.</span>
                <button
                  type="button"
                  class="fin-btn is-soft"
                  @click="editTotal(profileTotal)"
                >
                  Usar como novo total
                </button>
              </p>
              <PaymentTotal
                v-if="totalForm && view.next"
                :key="totalForm.amount"
                :view="view"
                :amount="totalForm.amount"
                :busy="busy"
                @save="saveTotal"
                @cancel="totalForm = null"
              />
              <PaymentMeter :view="view" amounts />
            </section>
            <div class="fin-columns">
              <PaymentTimeline
                :view="view"
                :busy="busy"
                :scanning="scanning"
                :receipts="finance?.receipts"
                @receipt="showReceipt"
                @save="save"
                @message="showMessage"
                @write="writeMessage"
                @scan="scan"
                @total="editTotal"
              />
              <div class="fin-columns__side">
                <PaymentMessages
                  ref="messages"
                  :view="view"
                  :contact-id="contact.id"
                  :conversation-id="paymentWindow.conversationId"
                  :is-conversation-open="isConversationOpen"
                  @insert="insertMessage"
                  @open-conversation="openConversation"
                />
                <PaymentCosts
                  :view="view"
                  :finance="finance"
                  :error="financeError"
                  :busy="busy"
                  :driver-value="
                    freightProfile(contact, freight?.id).driver_value
                  "
                  :contact="contact"
                  :freight-id="freight?.id || ''"
                  @save="save"
                  @retry="load()"
                  @driver-value="loadLater"
                />
              </div>
            </div>
            <p
              v-if="view.freight.status === 'active'"
              class="fin-window__leave"
            >
              A mudança não vai mais acontecer?
              <button type="button" class="fin-btn" @click="askCancel">
                <span class="i-lucide-ban size-4" aria-hidden="true" />
                Cliente desistiu
              </button>
            </p>
          </template>
          <p v-else-if="loadingContact" class="fin-window__empty" role="status">
            Carregando os pagamentos…
          </p>
          <div v-else-if="contactFailed" class="fin-window__empty" role="alert">
            <p>Não deu para carregar os pagamentos. Confira a internet.</p>
            <button type="button" class="fin-btn is-main" @click="loadContact">
              Tentar de novo
            </button>
          </div>
          <p v-else class="fin-window__empty">
            {{ contact.name || 'Este cliente' }} ainda não tem pagamentos no
            hub. Eles aparecem aqui quando o contrato for feito com o valor do
            frete.
          </p>
        </div>
        <template v-if="!filled">
          <span
            v-for="edge in RESIZE_EDGES"
            :key="edge"
            class="fin-edge"
            :class="`is-${edge}`"
            aria-hidden="true"
            @pointerdown="startGesture(edge, $event)"
          />
        </template>
      </section>
    </Transition>
    <button
      v-if="paymentWindow.minimized"
      type="button"
      class="rotta-fin fin-pill"
      title="Voltar ao Financeiro"
      @click="restore"
    >
      <span class="fin-pill__icon" aria-hidden="true">
        <span class="i-lucide-wallet size-4" />
      </span>
      <span class="fin-pill__text">{{ pillText }}</span>
      <span
        class="fin-pill__close"
        role="button"
        tabindex="0"
        aria-label="Fechar o Financeiro"
        @click.stop="closePayments"
        @keydown.enter.stop.prevent="closePayments"
      >
        <span class="i-lucide-x size-3.5" aria-hidden="true" />
      </span>
    </button>
  </Teleport>
  <ReceiptWindow
    v-if="openReceipt"
    :receipt="openReceipt.receipt"
    :stage="openReceipt.stage"
    @close="openReceipt = null"
    @message="showMessage"
  />
</template>

<style src="./tokens.css"></style>

<style scoped>
.fin-window {
  position: fixed;
  z-index: 70;
  display: flex;
  flex-direction: column;
  min-width: 0;
  overflow: hidden;
  background: var(--f-paper);
  border-radius: 1.125rem;
  box-shadow:
    0 0 0 0.5px rgb(0 0 0 / 0.2),
    0 28px 70px rgb(30 20 10 / 0.3),
    0 8px 22px rgb(30 20 10 / 0.14);
}

.fin-window.is-filled {
  inset: 0.75rem;
}

.fin-window.is-dragging {
  user-select: none;
}

.fin-window__bar {
  position: relative;
  display: flex;
  flex: 0 0 auto;
  align-items: center;
  justify-content: space-between;
  height: 3.25rem;
  padding: 0 0.875rem;
  cursor: grab;
  touch-action: none;
  border-bottom: 1px solid var(--f-line);
}

.is-dragging .fin-window__bar {
  cursor: grabbing;
}

.fin-window__lights {
  display: flex;
  gap: 0.5rem;
}

.fin-window__lights button {
  display: grid;
  place-items: center;
  width: 1.375rem;
  height: 1.375rem;
  padding: 0;
  color: rgb(0 0 0 / 0.6);
  border: 0;
  border-radius: 999px;
  box-shadow: inset 0 0 0 1px rgb(0 0 0 / 0.12);
}

.fin-window__lights span {
  display: block;
  width: 0.75rem;
  height: 0.75rem;
}

.fin-window__lights .is-close {
  color: #fff;
  background: #e0574f;
}

.fin-window__lights .is-min {
  background: #e7b33f;
}

.fin-window__lights .is-max {
  background: #5ab55a;
}

.fin-window__title {
  position: absolute;
  inset-inline: 0;
  margin: 0;
  font-size: 0.875rem;
  font-weight: 650;
  text-align: center;
  pointer-events: none;
}

.fin-window__views {
  width: 11rem;
}

.fin-window__body {
  flex: 1 1 auto;
  min-height: 0;
  padding: 1rem;
  overflow-y: auto;
  overscroll-behavior: contain;
  container-type: inline-size;
}

.fin-window__empty {
  max-width: 26rem;
  margin: 3rem auto;
  font-size: 0.875rem;
  line-height: 1.5;
  color: var(--f-ink-2);
  text-align: center;
}

.fin-hero {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
  padding: 0 0.25rem 1rem;
}

.fin-hero__who {
  display: flex;
  align-items: center;
  gap: 0.75rem;
}

.fin-hero h3 {
  margin: 0;
  overflow: hidden;
  font-size: 1rem;
  font-weight: 650;
  letter-spacing: -0.01em;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.fin-hero__who p {
  margin: 0;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.fin-hero__money {
  display: flex;
  flex-wrap: wrap;
  align-items: flex-end;
  gap: 0.5rem 2rem;
}

.fin-hero__money p {
  margin: 0;
}

.fin-hero__money small {
  display: block;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.fin-hero__money strong {
  font-size: 2rem;
  font-weight: 700;
  line-height: 1.1;
  letter-spacing: -0.025em;
}

.fin-hero__money strong.is-good {
  color: var(--f-sage);
}

.fin-hero__side span {
  font-size: 0.875rem;
  font-weight: 550;
}

.fin-hero__total {
  display: inline-flex;
  gap: 0.5rem;
  align-items: center;
}

.fin-hero__total .fin-btn {
  min-height: 1.625rem;
  padding: 0.125rem 0.625rem;
  font-size: 0.75rem;
}

.fin-columns {
  display: grid;
  grid-template-columns: minmax(0, 1.08fr) minmax(0, 1fr);
  gap: 0.875rem;
  align-items: start;
}

.fin-columns__side {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
}

@container (max-width: 46rem) {
  .fin-columns {
    grid-template-columns: minmax(0, 1fr);
  }
}

@media (max-width: 720px) {
  .fin-window.is-filled {
    inset: 0;
    border-radius: 0;
  }

  .fin-window__title {
    display: none;
  }

  .fin-hero__total .fin-btn {
    min-height: 2.25rem;
  }

  .fin-window__lights button {
    width: 1.75rem;
    height: 1.75rem;
  }

  .fin-window__body {
    padding: 0.875rem 0.75rem 1.5rem;
  }
}

.fin-edge {
  position: absolute;
  touch-action: none;
}

.fin-edge.is-n,
.fin-edge.is-s {
  inset-inline: 0.875rem;
  height: 0.375rem;
  cursor: ns-resize;
}

.fin-edge.is-e,
.fin-edge.is-w {
  inset-block: 0.875rem;
  width: 0.375rem;
  cursor: ew-resize;
}

.fin-edge.is-n {
  top: 0;
}

.fin-edge.is-s {
  bottom: 0;
}

.fin-edge.is-e {
  right: 0;
}

.fin-edge.is-w {
  left: 0;
}

.fin-edge.is-ne,
.fin-edge.is-nw,
.fin-edge.is-se,
.fin-edge.is-sw {
  width: 0.875rem;
  height: 0.875rem;
}

.fin-edge.is-ne {
  top: 0;
  right: 0;
  cursor: nesw-resize;
}

.fin-edge.is-nw {
  top: 0;
  left: 0;
  cursor: nwse-resize;
}

.fin-edge.is-se {
  right: 0;
  bottom: 0;
  cursor: nwse-resize;
}

.fin-edge.is-sw {
  bottom: 0;
  left: 0;
  cursor: nesw-resize;
}

/* Above the map's pill when both are minimized. */
.fin-pill {
  position: fixed;
  right: 1.25rem;
  bottom: 4.5rem;
  z-index: 70;
  display: inline-flex;
  align-items: center;
  gap: 0.5rem;
  max-width: min(24rem, calc(100vw - 2.5rem));
  height: 2.75rem;
  padding: 0 0.5rem 0 0.375rem;
  font-size: 0.8125rem;
  font-weight: 600;
  background: var(--f-card);
  border: 0;
  border-radius: 999px;
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 12px 30px rgb(30 20 10 / 0.24);
}

.fin-pill__icon {
  display: grid;
  flex: 0 0 auto;
  width: 2rem;
  height: 2rem;
  place-items: center;
  color: #fff;
  background: linear-gradient(180deg, #4aa67c, #2f7a57);
  border-radius: 999px;
}

.fin-pill__text {
  overflow: hidden;
  text-overflow: ellipsis;
  white-space: nowrap;
}

.fin-pill__close {
  display: grid;
  flex: 0 0 auto;
  width: 1.75rem;
  height: 1.75rem;
  place-items: center;
  color: var(--f-ink-2);
  border-radius: 999px;
}

.fin-pill__close:hover {
  background: var(--f-field);
}

.fin-window-enter-active,
.fin-window-leave-active {
  transition:
    opacity 200ms var(--f-ease),
    transform 220ms var(--f-ease);
}

.fin-window-enter-from,
.fin-window-leave-to {
  opacity: 0;
  transform: scale(0.97);
}

@media (prefers-reduced-motion: reduce) {
  .fin-window-enter-from,
  .fin-window-leave-to {
    transform: none;
  }
}

.fin-window__leave {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem 0.75rem;
  align-items: center;
  justify-content: center;
  padding: 0.875rem 0 0.25rem;
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.fin-gone {
  display: grid;
  gap: 0.75rem;
  justify-items: center;
  max-width: 28rem;
  padding: 2rem 0;
  margin: 0 auto;
  text-align: center;
}

.fin-gone h3 {
  margin: 0;
  font-size: 1.125rem;
  font-weight: 700;
  letter-spacing: -0.01em;
}

.fin-gone p {
  margin: 0;
  font-size: 0.875rem;
  line-height: 1.45;
  color: var(--f-ink-2);
}

.fin-gone strong {
  font-size: 1rem;
  font-weight: 650;
}

.fin-gone strong.is-wait {
  color: var(--f-amber);
}

.fin-hero__profile {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  align-items: center;
  margin: 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}
</style>
