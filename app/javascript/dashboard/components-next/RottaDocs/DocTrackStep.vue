<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed } from 'vue';
import { clientFirstName } from 'dashboard/helper/hubClientNotice';
import ClientNoticeCard from '../RottaHub/ClientNoticeCard.vue';
import DriverNoticeCard from './DriverNoticeCard.vue';
import { DOC_TYPES, SEND_STEPS } from './docFields';

// Step 4: the document on its way, step by step as it happens, who has already
// signed, and the message that goes with it.
const props = defineProps({
  type: { type: String, required: true },
  maker: { type: Object, required: true },
  contact: { type: Object, default: () => ({}) },
  // The document on the client's trail: it follows the signatures live.
  doc: { type: Object, default: null },
  move: { type: Object, default: null },
  conversationId: { type: [Number, String], default: null },
  isConversationOpen: { type: Boolean, default: false },
});
const emit = defineEmits(['insert', 'insertVideo', 'openConversation']);

const { options, progress, reached, review, slow, stepDone } = props.maker;
const failed = computed(() => Boolean(progress.value?.error));
const done = computed(() => progress.value?.job === 'completed');
const retrying = computed(
  () => !failed.value && Number(progress.value?.attempts) > 1 && !done.value
);
const title = computed(() => {
  const { name } = DOC_TYPES[props.type];
  if (done.value)
    return props.type === 'service_order'
      ? `${name} enviada`
      : `${name} enviado`;
  if (failed.value) return 'O envio parou';
  if (slow.value) return 'Ainda enviando';
  return SEND_STEPS[stepDone.value]?.label || 'Enviando';
});

// The trail may arrive a moment after the send: until then, what was sent.
const WAITING = ['sending', 'sent', 'viewed', 'partial', 'signed'];
const sentDoc = computed(() =>
  WAITING.includes(props.doc?.state)
    ? props.doc
    : {
        state: 'sent',
        deadline_at: progress.value?.deadline_at,
        signers: (review.value?.signers || []).map(signer => ({
          ...signer,
          status: 'pending',
        })),
      }
);

const ROLE = { customer: 'Cliente', driver: 'Motorista' };
const people = computed(() => {
  const list = [...(review.value?.signers || [])];
  if (options.order === 'driver_first') list.reverse();
  const signed = role =>
    sentDoc.value.signers?.find(item => item.role === role)?.status;
  return list.map((signer, index) => {
    const status = signed(signer.role);
    const inTurn = list.length > 1 && options.order !== 'simultaneous';
    const waitsTurn = inTurn && index > 0 && signed(list[0].role) !== 'signed';
    let text = 'Recebe o link no fim do envio';
    let state = 'next';
    if (status === 'signed') [text, state] = ['Assinou', 'done'];
    else if (status === 'refused') [text, state] = ['Recusou', 'failed'];
    else if (done.value && waitsTurn)
      text = `Recebe depois que ${clientFirstName(list[0].name)} assinar`;
    else if (done.value)
      [text, state] = [
        sentDoc.value.state === 'viewed' && list.length === 1
          ? 'Abriu o documento, falta assinar'
          : 'Já tem o link, falta assinar',
        'now',
      ];
    return { ...signer, text, state };
  });
});
const allSigned = computed(
  () =>
    people.value.length > 0 && people.value.every(item => item.state === 'done')
);

// 0 to 1 along the road: the last stretch is the signature.
const along = computed(() => {
  if (allSigned.value) return 1;
  if (done.value) return 2 / 3;
  // ClickSign has it from the fourth step on, and WhatsApp when all is sent.
  const step = Math.max(stepDone.value, 0);
  if (step <= 3) return step / 9;
  return 1 / 3 + (step - 3) / (SEND_STEPS.length - 3) / 3;
});
// The paper waits between two stops, never over one of them.
const paperAt = computed(
  () => Math.min(Math.floor(along.value * 3 + 0.001), 2) / 3 + 1 / 6
);
const STOPS = [
  { key: 'rotta', name: 'Rotta', icon: 'i-lucide-file-text', at: 0 },
  {
    key: 'clicksign',
    name: 'ClickSign',
    icon: 'i-lucide-pen-line',
    at: 1 / 3,
  },
  {
    key: 'whatsapp',
    name: 'WhatsApp',
    icon: 'i-ri-whatsapp-fill',
    at: 2 / 3,
  },
  { key: 'signed', name: 'Assinado', icon: 'i-lucide-signature', at: 1 },
];

const stateOf = index => {
  if (index < stepDone.value) return 'done';
  if (index > stepDone.value) return 'next';
  return failed.value ? 'failed' : 'now';
};
const ICON = {
  done: 'i-lucide-check',
  now: 'i-lucide-loader-circle motion-safe:animate-spin',
  failed: 'i-lucide-x',
};
const time = at =>
  at
    ? new Date(at).toLocaleTimeString('pt-BR', {
        hour: '2-digit',
        minute: '2-digit',
        second: '2-digit',
      })
    : '';
const hasDriver = computed(() =>
  (review.value?.signers || []).some(signer => signer.role === 'driver')
);
const driver = computed(() =>
  (review.value?.signers || []).find(signer => signer.role === 'driver')
);
</script>

<template>
  <div class="doc-track" :class="{ 'is-over': done }">
    <section class="doc-track__road">
      <header aria-live="polite">
        <h3>{{ title }}</h3>
        <p v-if="failed" class="is-failed" role="alert">
          {{ progress.error }}
        </p>
        <p v-else-if="allSigned">Todo mundo assinou.</p>
        <p v-else-if="done">
          O link já saiu. Esta tela acompanha a assinatura sozinha.
        </p>
        <p v-else-if="slow">
          A ClickSign está demorando. O envio continua sozinho, pode fechar.
        </p>
        <p v-else-if="retrying">
          A ClickSign não respondeu na primeira vez. Tentando de novo, sem
          mandar em dobro.
        </p>
        <p v-else>Leva uns 15 segundos. Pode fechar que o envio continua.</p>
      </header>

      <div
        class="road"
        :class="{ 'is-stopped': failed }"
        :style="{ '--along': along, '--paper': paperAt }"
        aria-hidden="true"
      >
        <span class="road__line"><span /></span>
        <span
          v-for="stop in STOPS"
          :key="stop.key"
          class="road__stop"
          :class="{ 'is-reached': along >= stop.at }"
          :style="{ '--at': stop.at }"
        >
          <span><span class="size-5" :class="stop.icon" /></span>
          {{ stop.name }}
        </span>
        <span v-if="!allSigned" class="road__paper">
          <span class="i-lucide-send size-3.5" />
        </span>
      </div>

      <ol class="doc-track__steps">
        <li
          v-for="(item, index) in SEND_STEPS"
          :key="item.key"
          :class="`is-${stateOf(index)}`"
          :aria-current="stateOf(index) === 'now' ? 'step' : undefined"
        >
          <span aria-hidden="true">
            <span class="size-3.5" :class="ICON[stateOf(index)]" />
          </span>
          <span>{{ stateOf(index) === 'done' ? item.done : item.label }}</span>
          <time v-if="stateOf(index) === 'done'">
            {{ time(reached[index + 1]) }}
          </time>
        </li>
        <li
          v-for="person in people"
          :key="person.role"
          class="is-person"
          :class="`is-${person.state}`"
        >
          <span aria-hidden="true">
            <span
              class="size-3.5"
              :class="
                person.state === 'done'
                  ? 'i-lucide-check'
                  : person.state === 'failed'
                    ? 'i-lucide-x'
                    : 'i-lucide-signature'
              "
            />
          </span>
          <span>
            {{ clientFirstName(person.name) || ROLE[person.role] }}
            <small>{{ ROLE[person.role] }}. {{ person.text }}</small>
          </span>
        </li>
      </ol>
    </section>

    <section v-if="done || slow" class="doc-track__say">
      <ClientNoticeCard
        v-if="type !== 'service_order'"
        :contact="contact"
        :doc="sentDoc"
        :doc-key="type"
        :move="move"
        :conversation-id="conversationId"
        :is-conversation-open="isConversationOpen"
        @insert="emit('insert', $event)"
        @insert-video="emit('insertVideo', $event)"
        @open-conversation="emit('openConversation')"
      />
      <DriverNoticeCard
        v-if="hasDriver"
        :driver="driver"
        :doc="sentDoc"
        :doc-key="type"
        :move="move"
      />
    </section>
  </div>
</template>

<style scoped>
.doc-track {
  display: grid;
  gap: 1rem;
  max-width: 34rem;
  margin: 0 auto;
}

.doc-track.is-over {
  max-width: 64rem;
}

.doc-track__road {
  min-width: 0;
  padding: 1.25rem;
  background: var(--f-card);
  border-radius: 1.25rem;
  box-shadow: 0 0 0 0.5px var(--f-line);
}

.doc-track__say {
  display: grid;
  gap: 1rem;
  align-content: start;
  min-width: 0;
  animation: track-in 320ms var(--f-ease);
}

@keyframes track-in {
  from {
    opacity: 0;
    transform: translateY(0.5rem);
  }
}

.doc-track header {
  text-align: center;
}

.doc-track h3 {
  margin: 0 0 0.25rem;
  font-size: 1.1875rem;
  font-weight: 650;
  letter-spacing: -0.012em;
}

.doc-track header p {
  max-width: 24rem;
  min-height: 2.5rem;
  margin: 0 auto;
  font-size: 0.8125rem;
  line-height: 1.5;
  color: var(--f-ink-2);
  text-wrap: pretty;
}

.doc-track header p.is-failed {
  color: var(--f-brick);
}

.road {
  --from: 1.75rem;

  position: relative;
  height: 5rem;
  margin: 1rem 0.25rem 1.25rem;
}

.road__line {
  position: absolute;
  top: 1.3125rem;
  right: var(--from);
  left: var(--from);
  height: 0.25rem;
  overflow: hidden;
  background: var(--f-field);
  border-radius: 999px;
}

.road__line span {
  position: absolute;
  inset: 0;
  background: var(--f-sage-fill);
  border-radius: inherit;
  transform: scaleX(var(--along));
  transform-origin: left;
  transition: transform 700ms cubic-bezier(0.77, 0, 0.175, 1);
}

.road__stop {
  position: absolute;
  top: 0;
  left: calc(var(--from) + (100% - var(--from) * 2) * var(--at));
  display: grid;
  gap: 0.375rem;
  font-size: 0.75rem;
  font-weight: 500;
  color: var(--f-ink-2);
  transform: translateX(-50%);
  justify-items: center;
}

.road__stop > span {
  display: grid;
  width: 2.875rem;
  height: 2.875rem;
  color: var(--f-ink-3);
  background: var(--f-paper);
  border-radius: 999px;
  box-shadow: inset 0 0 0 1.5px var(--f-line);
  transition:
    color 300ms ease,
    background-color 300ms ease;
  place-items: center;
}

.road__stop.is-reached {
  color: var(--f-ink);
}

.road__stop.is-reached > span {
  color: #fff;
  background: #3b8f68;
  box-shadow: inset 0 1px 0 rgb(255 255 255 / 0.25);
}

.road__paper {
  position: absolute;
  top: 0.6875rem;
  left: calc(var(--from) + (100% - var(--from) * 2) * var(--paper));
  display: grid;
  width: 1.5rem;
  height: 1.5rem;
  color: #fff;
  background: linear-gradient(
    180deg,
    var(--rotta-accent-top, #ba6b42),
    var(--rotta-accent-bottom, #a45730)
  );
  border-radius: 999px;
  box-shadow: 0 2px 5px rgb(60 30 15 / 0.3);
  transform: translateX(-50%);
  transition: left 700ms cubic-bezier(0.77, 0, 0.175, 1);
  place-items: center;
}

.is-over .road__paper {
  opacity: 0;
}

.road.is-stopped .road__paper {
  background: var(--f-brick);
}

.doc-track__steps {
  padding: 0;
  margin: 0;
  list-style: none;
}

.doc-track li {
  position: relative;
  display: flex;
  gap: 0.75rem;
  align-items: center;
  min-height: 2.25rem;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.doc-track li + li::before {
  position: absolute;
  top: -0.375rem;
  left: 0.75rem;
  width: 1px;
  height: 0.75rem;
  content: '';
  background: var(--f-line);
}

.doc-track li > span:first-child {
  display: grid;
  flex: 0 0 auto;
  width: 1.5rem;
  height: 1.5rem;
  background: var(--f-field);
  border-radius: 999px;
  place-items: center;
}

.doc-track li > span:nth-child(2) {
  flex: 1 1 auto;
  min-width: 0;
}

.doc-track li time {
  font-size: 0.75rem;
  color: var(--f-ink-3);
}

.doc-track li small {
  display: block;
  font-size: 0.75rem;
  font-weight: 450;
  color: var(--f-ink-2);
}

.doc-track li.is-person {
  min-height: 3rem;
  font-weight: 600;
  color: var(--f-ink);
}

.doc-track .is-done > span:first-child {
  color: var(--f-sage);
  background: var(--f-sage-soft);
}

.doc-track .is-now {
  font-weight: 600;
  color: var(--f-ink);
}

.doc-track .is-now > span:first-child {
  color: var(--f-accent);
  background: var(--f-accent-soft);
}

.doc-track .is-person.is-now > span:first-child {
  color: var(--f-amber);
  background: var(--f-amber-soft);
}

.doc-track li.is-failed {
  color: var(--f-brick);
}

.doc-track .is-failed > span:first-child {
  background: var(--f-brick-soft);
}

@container (min-width: 46rem) {
  .doc-track.is-over {
    grid-template-columns: minmax(0, 1fr) minmax(0, 1fr);
    align-items: start;
  }
}

@media (prefers-reduced-motion: reduce) {
  .doc-track__say {
    animation: none;
  }

  .road__line span,
  .road__paper {
    transition: none;
  }
}
</style>
