<script setup>
import { computed, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import CrewCard from './CrewCard.vue';
import DatesEditor from './DatesEditor.vue';
import FinishChecks from './FinishChecks.vue';
import LabelSwap from './LabelSwap.vue';
import RequestCard from './RequestCard.vue';
import SureButton from '../RottaPayments/SureButton.vue';
import { useCalendarActions } from './actions';
import { useAlert } from 'dashboard/composables';
import { useAccount } from 'dashboard/composables/useAccount';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { frontendURL } from 'dashboard/helper/URLHelper';
import { openHubDoc } from 'dashboard/helper/hubDocWindow';
import { hubTone } from 'dashboard/helper/rottaHubTrail';
import { openPayments } from 'dashboard/helper/rottaPayments';
import { openRouteMap } from 'dashboard/helper/rottaRouteMap';
import { holidayOf, holidayText } from 'dashboard/helper/rottaHolidays';
import {
  KINDS,
  canUndo,
  dateRange,
  diffDays,
  doneReason,
  evidence,
  groupLog,
  isDone,
  isOver,
  pickupEnd,
  plural,
  relativeDay,
  shortDay,
  tripStatus,
  unconfirmedKind,
} from 'dashboard/helper/rottaCalendar';

// Everything about one client's move, and the way to each part of the chat.
const props = defineProps({
  move: { type: Object, required: true },
  // Opens straight on the editor: 'pickup' or 'delivery'.
  edit: { type: String, default: '' },
});

const router = useRouter();
const { accountId } = useAccount();
const { today, undo, read, mark, finish, isBusy } = useCalendarActions();
const editing = ref(props.edit);
// Another client, not a refresh of this one: what is being chosen stays.
watch([() => props.move.id, () => props.edit], () => {
  editing.value = props.edit;
});

const status = computed(() => tripStatus(props.move, today.value));
const days = computed(() => {
  const { delivery_on: delivery } = props.move;
  const count = delivery ? diffDays(pickupEnd(props.move), delivery) : -1;
  if (count < 0) return '';
  return count
    ? plural(count, 'dia de viagem', 'dias de viagem')
    : 'No mesmo dia';
});
const over = computed(() => isOver(props.move));
const doubt = computed(() =>
  props.move.requests.length ? '' : unconfirmedKind(props.move, today.value)
);
// "Já foi entregue" waits for the pickup, and the late one is asked on top.
const canMark = kind => {
  const { move } = props;
  if (isDone(move, kind) || doubt.value === kind) return false;
  if (kind === 'pickup') return move.starts_on <= today.value;
  return Boolean(move.delivery_on) && move.starts_on <= today.value;
};
const doneInfo = kind => ({
  done: isDone(props.move, kind) && KINDS[kind].done,
  reason: isDone(props.move, kind) ? doneReason(props.move, kind) : {},
  // What a person or the conversation said can be taken back here.
  canUnmark: props.move.done_by?.[kind] === 'said',
  canMark: canMark(kind),
});
const holidaysOf = (first, last) =>
  [first, last !== first && last]
    .filter(Boolean)
    .map(day => holidayOf(day))
    .filter(Boolean)
    .map(holidayText);
const stops = computed(() => {
  const { move } = props;
  return [
    {
      kind: 'pickup',
      name: 'Coleta',
      icon: 'i-lucide-truck',
      when: dateRange(move.starts_on, move.ends_on, today.value),
      ago: relativeDay(move.starts_on, today.value),
      holidays: holidaysOf(move.starts_on, move.ends_on),
      ...doneInfo('pickup'),
      place: move.origin,
      address: move.origin_address,
    },
    {
      kind: 'delivery',
      name: 'Entrega',
      icon: 'i-lucide-package-check',
      when: dateRange(move.delivery_on, null, today.value),
      ago: move.delivery_on && relativeDay(move.delivery_on, today.value),
      holidays: holidaysOf(move.delivery_on),
      ...doneInfo('delivery'),
      place: move.destination,
      address: move.destination_address,
    },
  ];
});

// Delivered (or late) and still in Clientes Fechados: what is missing for
// Finalizados, and the button once nothing holds it back.
const finishRow = computed(() => {
  const { finish: state, proof, signing } = props.move;
  return state ? { finish: state, proof: proof?.delivery, signing } : null;
});
const finishing = computed(() => isBusy(`finish-${props.move.id}`));

// The contract keeps its own dates: say it when they are not these ones, until
// each one has happened.
const contractGap = computed(() => {
  const { freight, starts_on: start, delivery_on: delivery } = props.move;
  if (!freight) return '';
  const pickup = freight.collection_date;
  const other = freight.delivery_date;
  const gaps = [
    pickup &&
      !isDone(props.move, 'pickup') &&
      (pickup < start || pickup > pickupEnd(props.move)) &&
      `coleta ${shortDay(pickup, today.value)}`,
    other &&
      delivery &&
      !isDone(props.move, 'delivery') &&
      other !== delivery &&
      `entrega ${shortDay(other, today.value)}`,
  ].filter(Boolean);
  return gaps.length ? `No contrato ainda está ${gaps.join(' e ')}.` : '';
});

const DOCS = [
  { key: 'contract', name: 'Contrato' },
  { key: 'service_order', name: 'OS' },
  { key: 'inventory', name: 'Inventário' },
];
const TONES = {
  signed: { text: 'Assinado', icon: 'i-lucide-circle-check' },
  partial: { text: 'Falta assinar', icon: 'i-lucide-clock-3' },
  waiting: { text: 'Falta assinar', icon: 'i-lucide-clock-3' },
  alert: { text: 'Conferir', icon: 'i-lucide-circle-alert' },
  idle: { text: 'Não enviado', icon: 'i-lucide-circle-dashed' },
};
const docs = computed(() =>
  DOCS.map(doc => {
    const tone = hubTone(props.move.freight?.docs?.[doc.key]);
    return { ...doc, tone, ...(TONES[tone] || TONES.idle) };
  })
);
const target = () => ({
  contactId: props.move.contact_id,
  conversationId: props.move.id,
  freightId: props.move.freight?.id || '',
});
const openDoc = key =>
  openHubDoc({
    ...target(),
    docKey: key,
    closed: true,
    // Clients without a freight on the hub still have their dates here.
    dates: {
      collection_date: props.move.starts_on,
      delivery_date: props.move.delivery_on,
    },
  });

const route = computed(() => ({
  origin: props.move.origin_full,
  destination: props.move.destination_full,
}));
const actions = computed(() =>
  [
    {
      name: 'Conversa',
      icon: 'i-lucide-message-circle',
      run: () =>
        router.push(
          frontendURL(
            `accounts/${accountId.value}/conversations/${props.move.id}`
          )
        ),
    },
    {
      name: 'Mapa',
      icon: 'i-lucide-map',
      off: !route.value.origin && !route.value.destination,
      run: () => openRouteMap({ ...route.value, title: props.move.name }),
    },
    {
      name: 'Documentos',
      icon: 'i-lucide-file-text',
      run: () => openDoc('contract'),
    },
    {
      name: 'Financeiro',
      icon: 'i-lucide-wallet',
      run: () => openPayments(target()),
    },
  ].filter(Boolean)
);

const SOURCES = {
  person: 'Mudado por',
  hub: 'Veio do hub',
  contract: 'Veio do contrato',
  system: 'Atualizado pelo sistema',
};
const history = computed(() => groupLog(props.move.log));
const author = group => {
  if (group.source === 'ai') return evidence(group);
  return group.source === 'person'
    ? `${SOURCES.person} ${group.by || 'alguém da equipe'}`
    : SOURCES[group.source] || SOURCES.system;
};
const moment = value =>
  new Intl.DateTimeFormat('pt-BR', {
    timeZone: 'America/Sao_Paulo',
    day: '2-digit',
    month: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
  }).format(new Date(value));
const undone = group => group.entries.every(entry => entry.undone);
const undoBusy = computed(() => isBusy(`undo-${props.move.id}`));
const reading = computed(() => isBusy(`read-${props.move.id}`));
const marking = kind => isBusy(`done-${props.move.id}-${kind}`);

const copy = async address => {
  await copyTextToClipboard(address);
  useAlert('Endereço copiado.');
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <article class="cal-move">
    <header class="cal-move__head">
      <Avatar
        :name="move.name"
        :src="move.photo || ''"
        :size="56"
        rounded-full
      />
      <div>
        <h2>{{ move.name }}</h2>
        <p :class="`is-${status.key}`">
          <Icon v-if="over" icon="i-lucide-circle-check" />
          {{ status.text }}
        </p>
      </div>
    </header>

    <div class="cal-move__actions">
      <button
        v-for="action in actions"
        :key="action.name"
        type="button"
        :disabled="action.off"
        @click="action.run"
      >
        <Icon :icon="action.icon" />
        {{ action.name }}
      </button>
    </div>

    <RequestCard
      v-for="request in move.requests"
      :key="`${request.kind}-${request.message_id}`"
      :move="move"
      :request="request"
    />

    <section v-if="doubt" class="cal-doubt" :aria-label="`Confirmar ${doubt}`">
      <h3>
        A {{ KINDS[doubt].name.toLowerCase() }} de
        {{ shortDay(doubt === 'pickup' ? pickupEnd(move) : move.delivery_on) }}
        já foi feita?
      </h3>
      <div>
        <button
          type="button"
          class="fin-btn is-good"
          :disabled="marking(doubt)"
          @click="mark(move, doubt, true)"
        >
          {{
            marking(doubt)
              ? 'Salvando…'
              : `Sim, foi ${KINDS[doubt].done.toLowerCase()}`
          }}
        </button>
        <button type="button" class="fin-btn" @click="editing = doubt">
          Não, mudar a data
        </button>
      </div>
    </section>

    <section
      v-if="finishRow && !doubt"
      class="fin-card cal-close"
      aria-label="Para finalizar"
    >
      <h3 class="cal-title">
        {{ move.finish.ready ? 'Pronta para finalizar' : 'Para finalizar' }}
      </h3>
      <FinishChecks :row="finishRow" :today="today" />
      <template v-if="move.finish.ready">
        <LabelSwap />
        <SureButton
          label="Finalizar mudança"
          sure="Confirmar: já acabou"
          icon="i-lucide-badge-check"
          :disabled="finishing"
          class="cal-close__button"
          @confirm="finish(move)"
        />
      </template>
    </section>

    <CrewCard v-if="!over" :move="move" />

    <DatesEditor
      v-if="editing"
      :key="move.id"
      :move="move"
      :focus="editing"
      @close="editing = ''"
    />
    <section v-else class="fin-card" aria-label="Coleta e entrega">
      <ol class="cal-trip">
        <li v-for="stop in stops" :key="stop.kind" :class="`is-${stop.kind}`">
          <span class="cal-tile"><Icon :icon="stop.icon" /></span>
          <div class="cal-trip__text">
            <p class="cal-trip__when">
              <span>{{ stop.name }}</span>
              <b>{{ stop.when }}</b>
              <span v-if="stop.done" class="cal-pill is-green">
                <Icon icon="i-lucide-check" />{{ stop.done }}
              </span>
              <small v-else-if="stop.ago">{{ stop.ago }}</small>
            </p>
            <div v-if="stop.reason.text" class="cal-trip__reason">
              <q v-if="stop.reason.quote">{{ stop.reason.quote }}</q>
              {{ stop.reason.text }}
            </div>
            <p v-for="text in stop.holidays" :key="text" class="cal-trip__off">
              <Icon icon="i-lucide-party-popper" />{{ text }}
            </p>
            <p v-if="stop.place" class="cal-trip__place">{{ stop.place }}</p>
            <button
              v-if="stop.address"
              type="button"
              class="cal-trip__address"
              :title="`Copiar o endereço da ${stop.name.toLowerCase()}`"
              @click="copy(stop.address)"
            >
              {{ stop.address }}
              <Icon icon="i-lucide-copy" />
            </button>
            <SureButton
              v-if="stop.canMark"
              :label="`Já foi ${KINDS[stop.kind].done.toLowerCase()}`"
              :sure="`Confirmar ${KINDS[stop.kind].name.toLowerCase()} feita`"
              icon="i-lucide-check"
              :disabled="marking(stop.kind)"
              class="cal-trip__mark"
              @confirm="mark(move, stop.kind, true)"
            />
            <SureButton
              v-else-if="stop.canUnmark"
              label="Desmarcar"
              sure="Ainda não foi feita?"
              :disabled="marking(stop.kind)"
              class="cal-trip__mark"
              @confirm="mark(move, stop.kind, false)"
            />
            <p v-if="stop.kind === 'pickup' && days" class="cal-trip__days">
              {{ days }}
            </p>
          </div>
        </li>
      </ol>
      <p v-if="move.note || move.agreed" class="cal-move__note">
        <b>Combinado:</b>
        {{ [move.note, move.agreed].filter(Boolean).join('. ') }}
      </p>
      <p v-if="contractGap" class="cal-move__gap">{{ contractGap }}</p>
      <div class="cal-move__buttons">
        <button
          type="button"
          class="fin-btn is-soft"
          @click="editing = 'pickup'"
        >
          <Icon icon="i-lucide-calendar-cog" /> Mudar datas
        </button>
        <button
          type="button"
          class="fin-btn"
          :disabled="reading"
          title="A IA relê os últimos dias da conversa e mostra se combinaram outro dia"
          @click="read(move)"
        >
          <Icon
            :icon="reading ? 'i-lucide-loader-circle' : 'i-lucide-sparkles'"
            :class="{ 'animate-spin': reading }"
          />
          {{ reading ? 'Lendo…' : 'Ler a conversa' }}
        </button>
      </div>
    </section>

    <CrewCard v-if="over" :move="move" />

    <section v-if="move.freight" class="fin-card" aria-label="Documentos">
      <h3 class="cal-title">Documentos e pagamento</h3>
      <div class="cal-docs">
        <button
          v-for="doc in docs"
          :key="doc.key"
          type="button"
          :class="`is-${doc.tone}`"
          @click="openDoc(doc.key)"
        >
          <Icon :icon="doc.icon" />
          <b>{{ doc.name }}</b>
          <small>{{ doc.text }}</small>
        </button>
      </div>
      <button
        v-if="move.freight.stages"
        type="button"
        class="cal-move__paid"
        @click="openPayments(target())"
      >
        <span>
          {{ move.freight.paid }} de
          {{ plural(move.freight.stages, 'parcela paga', 'parcelas pagas') }}
        </span>
        <Icon icon="i-lucide-chevron-right" />
      </button>
    </section>

    <section v-if="history.length" class="fin-card" aria-label="Histórico">
      <h3 class="cal-title">Datas que mudaram</h3>
      <ol class="cal-log">
        <li
          v-for="group in history"
          :key="group.id"
          :class="{ 'is-undone': undone(group) }"
        >
          <p v-for="entry in group.entries" :key="entry.id">
            {{ KINDS[entry.kind].name }}{{ entry.done ? ' feita' : '' }}
            <s v-if="entry.from">
              {{ dateRange(entry.from, entry.from_end, today) }}
            </s>
            <b>{{ dateRange(entry.to, entry.to_end, today) }}</b>
          </p>
          <q v-if="group.quote">{{ group.quote }}</q>
          <small>
            {{ author(group) }}, {{ moment(group.at)
            }}<template v-if="undone(group)">. Desfeito</template>
          </small>
          <button
            v-if="canUndo(move, group)"
            type="button"
            class="fin-btn cal-log__undo"
            :disabled="undoBusy"
            @click="
              undo(
                move,
                group.entries.map(entry => entry.id)
              )
            "
          >
            {{ undoBusy ? 'Voltando…' : 'Desfazer' }}
          </button>
        </li>
      </ol>
    </section>
  </article>
</template>

<style scoped>
.cal-move {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}

.cal-close {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}

.cal-close .cal-close__button {
  min-height: 2.375rem;
}

.cal-close .cal-close__button.is-plain {
  color: #fff;
  background: linear-gradient(180deg, #38865f, #28704e);
}

.cal-move__head {
  display: flex;
  gap: 0.75rem;
  align-items: center;
}

.cal-move__head h2 {
  margin: 0;
  font-size: 1.125rem;
  font-weight: 700;
  line-height: 1.25;
  letter-spacing: -0.015em;
}

.cal-move__head p {
  margin: 0.125rem 0 0;
  font-size: var(--t-sm);
  color: var(--f-ink-2);
}

.cal-move__head p.is-open,
.cal-move__head p.is-late {
  color: var(--f-amber);
}

.cal-move__head p.is-done {
  display: flex;
  gap: 0.25rem;
  align-items: center;
  font-weight: 600;
  color: var(--f-sage);
}

.cal-doubt {
  padding: 0.875rem;
  background: color-mix(in srgb, var(--f-card), #e2ab4d 13%);
  border-radius: 1rem;
  box-shadow: 0 0 0 1px color-mix(in srgb, var(--f-card), #c98b22 45%);
}

.cal-doubt h3 {
  margin: 0;
  font-size: var(--t-md);
  font-weight: 650;
  line-height: 1.35;
  color: var(--f-ink);
}

.cal-doubt div {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  margin-top: 0.625rem;
}

.cal-doubt .fin-btn {
  flex: 1 1 auto;
}

.cal-move__actions {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  gap: 0.375rem;
}

.cal-move__actions button {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
  align-items: center;
  padding: 0.5625rem 0 0.4375rem;
  font-size: var(--t-2xs);
  font-weight: 550;
  color: var(--f-accent);
  background: var(--f-card);
  border: 0;
  border-radius: 0.875rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
  transition:
    background-color 140ms ease,
    transform 120ms var(--f-ease);
}

.cal-move__actions button:active:not(:disabled) {
  transform: scale(0.97);
}

.cal-move__actions button:disabled {
  color: var(--f-ink-3);
}

.cal-move__actions :deep(svg),
.cal-move__actions button > :first-child {
  width: 1.1875rem;
  height: 1.1875rem;
}

.cal-trip {
  padding: 0;
  margin: 0;
  list-style: none;
}

.cal-trip li {
  position: relative;
  display: flex;
  gap: 0.75rem;
}

/* The road between the truck and the box. */
.cal-trip li:first-child::before {
  position: absolute;
  top: 2rem;
  bottom: 0.375rem;
  left: 0.75rem;
  width: 2px;
  content: '';
  background: linear-gradient(
    180deg,
    var(--c-pickup-line),
    var(--c-delivery-line)
  );
  border-radius: 2px;
}

.cal-trip__text {
  flex: 1;
  min-width: 0;
}

.cal-trip li:first-child .cal-trip__text {
  padding-bottom: 1rem;
}

.cal-trip p {
  margin: 0;
}

.cal-trip__when {
  display: flex;
  flex-wrap: wrap;
  column-gap: 0.375rem;
  align-items: baseline;
  min-height: 1.625rem;
  font-size: var(--t-md);
  line-height: 1.625rem;
}

.cal-trip__when span {
  color: var(--f-ink-2);
}

.cal-trip__when b {
  font-weight: 650;
  color: var(--k);
}

.cal-trip__when small {
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}

.cal-trip__place {
  font-size: var(--t-md);
  font-weight: 550;
}

.cal-trip__address {
  padding: 0;
  margin-top: 0.0625rem;
  font-size: var(--t-sm);
  line-height: 1.4;
  color: var(--f-ink-2);
  text-align: left;
  background: transparent;
  border: 0;
}

.cal-trip__address > :last-child {
  display: inline-block;
  width: 0.8125rem;
  height: 0.8125rem;
  margin-left: 0.125rem;
  vertical-align: -0.125rem;
  color: var(--f-ink-3);
}

.cal-trip .cal-trip__reason {
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}

.cal-trip .cal-trip__reason q {
  display: block;
  font-size: var(--t-sm);
  font-style: normal;
  color: var(--f-ink);
}

.cal-trip .cal-trip__off {
  display: flex;
  gap: 0.25rem;
  align-items: center;
  font-size: var(--t-xs);
  font-weight: 600;
  color: var(--c-holiday);
}

.cal-trip__mark.cal-trip__mark {
  display: flex;
  width: fit-content;
  min-height: 1.75rem;
  padding: 0.125rem 0.6875rem;
  margin-top: 0.375rem;
  font-size: var(--t-xs);
}

.cal-trip__mark.cal-trip__mark:not(.is-main) {
  color: var(--f-ink);
  background: var(--f-field);
}

@media (pointer: coarse) {
  .cal-trip__mark.cal-trip__mark {
    min-height: 2.375rem;
    font-size: var(--t-sm);
  }
}

.cal-trip .cal-trip__days {
  margin-top: 0.5rem;
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}

.cal-move__note,
.cal-move__gap {
  padding-top: 0.625rem;
  margin: 0.75rem 0 0;
  font-size: var(--t-sm);
  line-height: 1.45;
  color: var(--f-ink-2);
  border-top: 0.5px solid var(--f-line);
}

.cal-move__note b {
  font-weight: 600;
  color: var(--f-ink);
}

.cal-move__gap {
  color: var(--f-amber);
}

.cal-move__buttons {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 0.5rem;
  margin-top: 0.75rem;
}

.cal-move__buttons .fin-btn {
  padding-inline: 0.375rem;
  white-space: nowrap;
}

.cal-title {
  margin-bottom: 0.25rem;
}

.cal-docs {
  display: grid;
  grid-template-columns: repeat(3, minmax(0, 1fr));
  gap: 0.375rem;
  margin-top: 0.5rem;
}

.cal-docs button {
  display: flex;
  flex-direction: column;
  align-items: flex-start;
  padding: 0.5rem;
  font-size: var(--t-sm);
  color: var(--f-ink-2);
  text-align: left;
  background: var(--f-field);
  border: 0;
  border-radius: 0.75rem;
}

.cal-docs b {
  margin-top: 0.25rem;
  font-weight: 600;
  color: var(--f-ink);
}

.cal-docs small {
  font-size: var(--t-xs);
}

.cal-docs button > :first-child {
  width: 1.0625rem;
  height: 1.0625rem;
}

.cal-docs .is-signed {
  background: var(--f-sage-soft);
}

.cal-docs .is-signed > :first-child,
.cal-docs .is-signed small {
  color: color-mix(in srgb, var(--f-sage), var(--f-ink) 22%);
}

.cal-docs .is-partial > :first-child,
.cal-docs .is-waiting > :first-child,
.cal-docs .is-partial small,
.cal-docs .is-waiting small {
  color: var(--f-amber);
}

.cal-docs .is-alert > :first-child,
.cal-docs .is-alert small {
  color: var(--f-brick);
}

.cal-move__paid {
  display: flex;
  align-items: center;
  justify-content: space-between;
  width: 100%;
  min-height: 2rem;
  padding: 0.25rem 0.125rem 0;
  margin-top: 0.375rem;
  font-size: var(--t-sm);
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
}

.cal-log {
  padding: 0;
  margin: 0;
  list-style: none;
}

.cal-log li {
  display: grid;
  grid-template-columns: minmax(0, 1fr) auto;
  column-gap: 0.5rem;
  padding: 0.5rem 0;
  font-size: var(--t-sm);
  line-height: 1.45;
  color: var(--f-ink-2);
}

.cal-log li + li {
  border-top: 0.5px solid var(--f-line);
}

.cal-log li > * {
  grid-column: 1;
}

.cal-log p {
  margin: 0;
}

.cal-log s {
  margin: 0 0.25rem;
  opacity: 0.75;
}

.cal-log b {
  font-weight: 600;
  color: var(--f-ink);
}

.cal-log q {
  display: block;
  font-style: normal;
}

.cal-log small {
  font-size: var(--t-xs);
}

.cal-log .is-undone p {
  text-decoration: line-through;
}

.cal-log__undo.cal-log__undo {
  grid-row: 1 / span 4;
  grid-column: 2;
  align-self: start;
  min-height: 1.625rem;
  padding: 0.125rem 0.625rem;
  font-size: var(--t-xs);
}

@media (hover: hover) and (pointer: fine) {
  .cal-move__actions button:hover:not(:disabled) {
    background: var(--f-accent-soft);
  }

  .cal-trip__address:hover,
  .cal-move__paid:hover {
    color: var(--f-ink);
  }
}

@media (pointer: coarse) {
  .cal-log__undo.cal-log__undo {
    min-height: 2.25rem;
  }
}
</style>
