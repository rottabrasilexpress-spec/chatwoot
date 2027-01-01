<script setup>
import { computed, defineAsyncComponent, ref } from 'vue';
import CrewNotice from '../RottaCalendar/CrewNotice.vue';
import FinishNotice from '../RottaCalendar/FinishNotice.vue';
import FinishPopup from '../RottaCalendar/FinishPopup.vue';
import SignatureNotice from '../RottaCalendar/SignatureNotice.vue';
import QuoteTimeline from '../RottaQuotes/QuoteTimeline.vue';
import FutureMoveCard from '../RottaFuture/FutureMoveCard.vue';
import DriverOffer from '../RottaDriverOffer/DriverOffer.vue';
import DriverOfferButton from '../RottaDriverOffer/DriverOfferButton.vue';
import PersonBar from '../RottaPerson/PersonBar.vue';
import PaperBar from '../RottaHub/PaperBar.vue';
import PersonChip from '../RottaPerson/PersonChip.vue';
import ClientNoticeCard from '../RottaHub/ClientNoticeCard.vue';
import DriverGroupCard from '../RottaHub/DriverGroupCard.vue';
import FreightPass from '../RottaHub/FreightPass.vue';
import PaymentTotal from '../RottaPayments/PaymentTotal.vue';
import PaymentTimeline from '../RottaPayments/PaymentTimeline.vue';
import MoveAsk from '../RottaMoves/MoveAsk.vue';
import MoveBar from '../RottaMoves/MoveBar.vue';
import CancelAsk from '../RottaMoves/CancelAsk.vue';
import { canceledView, cancelMessage } from 'dashboard/helper/moveCancel';
import LinkedMoveCard from '../RottaLinked/LinkedMoveCard.vue';
import AppIconDemo from '../RottaApp/AppIconDemo.vue';
import PhoneScreenDemo from '../RottaApp/PhoneScreenDemo.vue';
import DocDemo from '../RottaDocs/DocDemo.vue';
import HubDocCard from '../RottaHub/HubDocCard.vue';
import HubActivityNote from '../RottaHub/HubActivityNote.vue';
import { signKey } from 'dashboard/composables/useRottaCalendarAlerts';
import * as sample from './newsSample';
import '../RottaCalendar/calendar.css';
import '../RottaCalendar/notices.css';

// The real screen of the thing being taught, at its real size and place, with
// an invented client: the notices on the corner, the cards of the profile in
// the client's window. Nobody can click it and nothing here reaches the server.
const props = defineProps({
  scene: { type: String, required: true },
  place: { type: Object, required: true },
});
const RottaContactProfile = defineAsyncComponent(
  () =>
    import(
      'dashboard/routes/dashboard/conversation/contact/RottaContactProfile.vue'
    )
);

const row = computed(() =>
  props.scene === 'expired' ? sample.expired : sample.waiting
);
const progress = computed(() =>
  props.scene === 'sent' ? { [signKey(sample.waiting)]: { step: 'done' } } : {}
);
// What the pointer of the tour types stays from one step to the next.
const move = sample.contact.custom_attributes.rotta_move_profile;
const driverValue = ref('3.500,00');
const helpersValue = ref('');
const LINKED = {
  'linked-doubt': 'linkedDoubt',
  'linked-next': 'linkedNext',
  'linked-done': 'linkedDone',
};
const linkedSample = computed(() => sample[LINKED[props.scene] || 'linked']);
const isDocument = computed(() => props.scene.startsWith('doc-'));
const isPerson = computed(() => props.scene.startsWith('person'));
const title = computed(() => {
  if (props.scene === 'app-icon' || props.scene.startsWith('phone-'))
    return 'Tela do celular';
  if (isPerson.value || props.scene === 'paper') return 'Conversas';
  if (['group', 'pass', 'doc-driver'].includes(props.scene))
    return 'Inventário';
  if (props.scene === 'signing' || isDocument.value) return 'Contrato';
  if (['notes', 'part-paid', 'audio', 'reading'].includes(props.scene))
    return 'Conversa com Marina';
  if (props.scene.startsWith('move-')) return 'Transportes de Marina';
  if (
    props.scene.startsWith('total') ||
    ['gone-button', 'receipts'].includes(props.scene)
  )
    return 'Financeiro';
  if (props.scene.startsWith('gone')) return 'Cliente desistiu';
  return props.scene === 'driver'
    ? 'Frete para o motorista'
    : 'Perfil do cliente';
});
// A single card gets a window of its own size.
const isFull = computed(() => ['profile', 'driver'].includes(props.scene));
const isWindow = computed(() => props.place.kind === 'window');
const body = ref(null);
defineExpose({ body });
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div
    class="ns"
    :class="`is-${place.kind}`"
    :style="{
      left: `${place.left}px`,
      top: `${place.top}px`,
      width: `${place.width}px`,
      [isFull ? 'height' : 'maxHeight']: `${place.height}px`,
    }"
    inert
    aria-hidden="true"
  >
    <header v-if="isWindow" class="ns__bar">
      <span class="ns__lights"><i /><i /><i /></span>
      <strong>{{ title }}</strong>
      <span class="ns__tag">Exemplo</span>
    </header>
    <div
      ref="body"
      class="ns__body"
      :class="{
        'rotta-cal cal-notices': !isWindow,
        'is-flush': scene === 'driver',
      }"
    >
      <AppIconDemo v-if="scene === 'app-icon'" />
      <PhoneScreenDemo
        v-else-if="scene.startsWith('phone-')"
        :key="scene"
        :screen="scene === 'phone-list' ? 'list' : 'talk'"
      />
      <div v-else-if="scene === 'profile'" class="ns__profile">
        <div class="ns__client">
          <span class="ns__avatar">ME</span>
          <strong>{{ sample.contact.name }}</strong>
          <DriverOfferButton :contact="sample.contact" />
        </div>
        <RottaContactProfile
          :contact="sample.contact"
          :demo="sample.profileDemo"
        />
      </div>
      <DriverOffer
        v-else-if="scene === 'driver'"
        v-model:driver-value="driverValue"
        v-model:helpers-value="helpersValue"
        :profile="move"
        :cubage="sample.profileDemo.quote.cubage"
      />
      <QuoteTimeline
        v-else-if="scene === 'quotes' || scene === 'contract'"
        :key="scene"
        :sample="sample.quotes"
        :amount="scene === 'contract' ? 'R$ 5.000,00' : 'R$ 5.980,00'"
        :contract="scene === 'contract' ? 5000 : null"
      />
      <ClientNoticeCard
        v-else-if="scene === 'signing'"
        class="ns__notice"
        :contact="{ name: 'Marina Exemplo', phone_number: '+5511900000000' }"
        :doc="sample.justSent"
        doc-key="contract"
        :conversation-id="1"
        is-conversation-open
      />
      <HubDocCard
        v-else-if="scene === 'outside'"
        class="ns__notice"
        :doc="sample.justSent"
        doc-key="contract"
        :outside-sample="sample.outside"
      />
      <DocDemo
        v-else-if="isDocument"
        :key="scene"
        :step="scene.slice(4)"
        :sample="sample.document"
      />
      <div v-else-if="scene === 'part-paid'" class="ns__notes">
        <HubActivityNote v-bind="sample.partPaid" />
      </div>
      <PaymentTimeline
        v-else-if="scene === 'receipts'"
        :view="sample.receiptsView"
        :receipts="sample.receipts"
      />
      <div v-else-if="scene === 'notes'" class="ns__notes">
        <HubActivityNote
          v-for="note in sample.notes"
          :key="note.content"
          v-bind="note"
        />
      </div>
      <MoveBar
        v-else-if="scene === 'move-bar' || scene === 'move-two'"
        :key="scene"
        class="ns__moves"
        :contact="scene === 'move-bar' ? sample.moves.one : sample.moves.two"
        :freight-id="scene === 'move-bar' ? 'exemplo-1' : 'exemplo-2'"
      />
      <MoveAsk
        v-else-if="scene === 'move-new' || scene === 'move-clear'"
        :key="scene"
        who="Marina"
        :choice="scene === 'move-new' ? 'new' : 'clear'"
        :since="sample.today"
        :info="sample.moves.info"
        :docs="sample.moves.docs"
        :picked="sample.moves.picked"
        :has-signed="scene === 'move-clear'"
        can-go
      />
      <CancelAsk
        v-else-if="scene === 'gone-ask' || scene === 'gone-done'"
        :key="scene"
        who="Marina"
        reason="data"
        money="refund"
        :refund-day="sample.today"
        :info="sample.gone.info"
        :canceled="
          scene === 'gone-done' ? canceledView(sample.gone.freight) : null
        "
        :message="cancelMessage(sample.gone.freight, 'Marina')"
      />
      <div v-else-if="scene === 'gone-button'" class="ns__gone">
        <p class="ns__money">
          <small>Falta receber</small>
          <strong>R$ 4.000,00</strong>
        </p>
        <p class="fin-window__leave">
          A mudança não vai mais acontecer?
          <button type="button" class="fin-btn">
            <span class="i-lucide-ban size-4" aria-hidden="true" />
            Cliente desistiu
          </button>
        </p>
      </div>
      <div v-else-if="scene === 'audio'" class="ns__chat">
        <p class="ns__bubble">🎤 Áudio <i /> <time>14:41</time></p>
      </div>
      <div v-else-if="scene === 'reading'" class="ns__chat ns__read">
        <p
          v-for="line in sample.reading"
          :key="line.text"
          class="ns__line"
          :class="{ 'is-ours': line.ours }"
        >
          {{ line.text }} <time>{{ line.at }}</time>
        </p>
        <span class="ns__down">
          <i class="i-lucide-chevron-down" /><b>2</b>
        </span>
      </div>
      <LinkedMoveCard
        v-else-if="scene.startsWith('linked')"
        :key="scene"
        :contact="sample.linkedContact"
        :sample="linkedSample"
      />
      <div v-else-if="scene === 'pass'" class="rotta-fin">
        <FreightPass
          :contact="sample.passContact"
          :freight="sample.passFreight"
          closed
        />
      </div>
      <DriverGroupCard
        v-else-if="scene === 'group'"
        :contact="sample.groupContact"
        driver-phone="11900000000"
        driver-name="João Exemplo"
      />
      <PaymentTotal
        v-else-if="scene.startsWith('total')"
        :key="scene"
        :view="sample.payments"
        :amount="scene === 'total-far' ? 44000 : 4400"
      />
      <FutureMoveCard
        v-else-if="scene === 'future'"
        :conversation-id="1"
        :sample="sample.future"
      />
      <FinishNotice
        v-else-if="scene === 'finish'"
        :rows="[sample.finished]"
        :done="{}"
        :busy="{}"
        :today="sample.today"
        open
      />
      <FinishPopup
        v-else-if="scene === 'finish-pop'"
        :row="sample.finished"
        :today="sample.today"
        still
      />
      <div v-else-if="scene === 'person-done'" class="ns__chat">
        <div class="ns__card">
          <span class="ns__avatar">CE</span>
          <div>
            <strong>{{ sample.inNeed.name }}</strong>
            <p>{{ sample.inNeed.reply }}</p>
          </div>
        </div>
        <p class="ns__line">{{ sample.inNeed.last }} <time>14:40</time></p>
        <p class="ns__line is-ours">
          {{ sample.inNeed.reply }} <time>14:42</time>
        </p>
        <div class="ns__field">Digite uma mensagem</div>
      </div>
      <div v-else-if="scene === 'paper'" class="ns__chat">
        <p class="ns__line">Segue minha CNH em PDF <time>14:40</time></p>
        <PaperBar :conversation="sample.paperChat" name="Marina Exemplo" />
        <div class="ns__field">Digite uma mensagem</div>
      </div>
      <div v-else-if="isPerson" class="ns__chat">
        <div class="ns__card">
          <span class="ns__avatar">CE</span>
          <div>
            <strong>{{ sample.inNeed.name }}</strong>
            <p>{{ sample.inNeed.last }}</p>
            <PersonChip :conversation="sample.inNeed.chat" />
          </div>
        </div>
        <PersonBar
          :conversation="sample.inNeed.chat"
          :name="sample.inNeed.name"
        />
        <div class="ns__field">Digite uma mensagem</div>
      </div>
      <CrewNotice
        v-else-if="scene === 'crew'"
        :rows="sample.crew"
        :done="{}"
        :busy="{}"
        :today="sample.today"
        open
      />
      <SignatureNotice
        v-else
        :key="scene"
        :rows="[row]"
        :busy="{}"
        :progress="progress"
        :checks="sample.checks"
        :today="sample.today"
        open
      />
    </div>
  </div>
</template>

<style scoped>
.ns {
  position: absolute;
  display: flex;
  flex-direction: column;
  animation: ns-open 420ms var(--f-ease) both;
}

.ns.is-window {
  overflow: hidden;
  background: var(--f-paper);
  border-radius: 1rem;
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 30px 80px rgb(30 18 10 / 0.42);
}

.ns__bar {
  display: flex;
  flex-shrink: 0;
  gap: 0.75rem;
  align-items: center;
  height: 2.75rem;
  padding: 0 0.875rem;
  font-size: 0.8125rem;
  border-bottom: 0.5px solid var(--f-line);
}

.ns__bar strong {
  font-weight: 600;
}

.ns__notes {
  display: grid;
  grid-template-columns: minmax(0, 1fr);
  gap: 0.625rem;
  padding: 0.5rem 1rem;
  justify-items: center;
}

.ns__bubble {
  display: flex;
  gap: 0.5rem;
  align-items: center;
  width: fit-content;
  padding: 0.5rem 0.75rem;
  margin: 1rem;
  font-size: 0.9375rem;
  background: rgb(var(--slate-12) / 0.06);
  border-radius: 0.875rem 0.875rem 0.875rem 0.25rem;
}

.ns__chat.ns__read {
  position: relative;
  display: grid;
  gap: 0.5rem;
  padding: 1rem 1rem 4.25rem;
}

.ns__line {
  max-width: 78%;
  padding: 0.5rem 0.75rem;
  margin: 0;
  font-size: 0.9375rem;
  background: rgb(var(--slate-12) / 0.06);
  border-radius: 0.875rem;
  justify-self: start;
}

.ns__line.is-ours {
  background: color-mix(in srgb, var(--f-accent) 18%, transparent);
  justify-self: end;
}

.ns__line time {
  margin-left: 0.375rem;
  font-size: 0.75rem;
  opacity: 0.65;
}

.ns__down {
  position: absolute;
  right: 1rem;
  bottom: 1rem;
  display: grid;
  place-items: center;
  width: 2.625rem;
  height: 2.625rem;
  background: var(--f-card);
  border-radius: 999px;
  box-shadow: 0 4px 14px -4px rgb(11 20 26 / 0.4);
}

.ns__down i {
  width: 1.25rem;
  height: 1.25rem;
}

/* Same green counter as the real button. */
.ns__down b {
  position: absolute;
  top: -0.35rem;
  right: -0.2rem;
  min-width: 1.25rem;
  font-size: 0.6875rem;
  line-height: 1.25rem;
  color: #fff;
  text-align: center;
  background: #25a35a;
  border-radius: 999px;
}

.ns__bubble i {
  width: 0.875rem;
  height: 0.875rem;
  border: 2px solid var(--f-line);
  border-top-color: var(--f-accent);
  border-radius: 999px;
  animation: ns-turn 800ms linear infinite;
}

.ns__bubble time {
  font-size: 0.75rem;
  opacity: 0.65;
}

@keyframes ns-turn {
  to {
    transform: rotate(1turn);
  }
}

.ns__moves {
  padding: 0.25rem 1rem;
}

.ns__lights {
  display: flex;
  gap: 0.5rem;
}

.ns__lights i {
  width: 0.75rem;
  height: 0.75rem;
  background: #e0695e;
  border-radius: 999px;
}

.ns__lights i:nth-child(2) {
  background: #e0ac45;
}

.ns__lights i:nth-child(3) {
  background: #58a866;
}

.ns__tag {
  padding: 0.125rem 0.5rem;
  margin-left: auto;
  font-size: 0.6875rem;
  font-weight: 600;
  color: var(--f-accent);
  background: var(--f-accent-soft);
  border-radius: 999px;
}

.ns__body {
  min-height: 0;
  overflow: hidden auto;
  scrollbar-width: none;
}

.is-window .ns__body {
  flex: 1;
  padding: 1rem 0;
}

.ns__body {
  container-type: inline-size;
}

.ns__body :deep(*) {
  scroll-margin: 1.25rem;
}

.is-window .ns__body.is-flush {
  padding: 0;
  overflow: hidden;
}

.ns__client {
  display: flex;
  flex-direction: column;
  align-items: center;
  font-size: 0.9375rem;
}

.ns__client strong {
  margin-bottom: 1rem;
  font-weight: 600;
}

.ns__avatar {
  display: grid;
  place-items: center;
  width: 4rem;
  height: 4rem;
  margin-bottom: 0.5rem;
  font-size: 1.25rem;
  font-weight: 600;
  color: var(--f-accent);
  background: var(--f-accent-soft);
  border-radius: 999px;
}

.ns__gone {
  display: grid;
  gap: 1.5rem;
  padding: 1.25rem;
}

.ns__money {
  margin: 0;
}

.ns__money small,
.ns__money strong {
  display: block;
}

.ns__money strong {
  font-size: 1.75rem;
  font-weight: 700;
}

.fin-window__leave {
  display: flex;
  flex-wrap: wrap;
  gap: 0.75rem;
  align-items: center;
  margin: 0;
  font-size: 0.8125rem;
}

.ns__chat {
  padding: 0 0.75rem;
}

.ns__card {
  display: flex;
  gap: 0.75rem;
  padding: 0.75rem;
  margin-bottom: 1.5rem;
  background: var(--f-card);
  border-radius: 0.875rem;
}

.ns__card .ns__avatar {
  flex-shrink: 0;
  width: 2.75rem;
  height: 2.75rem;
  margin: 0;
  font-size: 0.875rem;
}

.ns__card strong {
  font-size: 0.875rem;
  font-weight: 600;
}

.ns__card p {
  margin: 0 0 0.5rem;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.ns__chat :deep(.person-bar) {
  margin: 0;
}

.ns__field {
  padding: 0.75rem 1rem;
  margin-top: 0.5rem;
  font-size: 0.875rem;
  color: var(--f-ink-3);
  background: var(--f-card);
  border-radius: 1.25rem;
}

@container (min-width: 700px) {
  .ns__profile {
    display: grid;
    grid-template-columns: 17.5rem minmax(0, 1fr);
    align-items: start;
  }
}

.is-window .ns__body > :deep(.qt),
.is-window .ns__body > :deep(.fmc),
.is-window .ns__body > .ns__notice {
  margin: 0 1rem;
}

.ns.is-corner .ns__body {
  position: static;
  display: block;
}

@keyframes ns-open {
  from {
    opacity: 0;
    filter: blur(6px);
    transform: translateY(14px) scale(0.97);
  }
}

@media (prefers-reduced-motion: reduce) {
  .ns {
    animation: none;
  }
}
</style>
