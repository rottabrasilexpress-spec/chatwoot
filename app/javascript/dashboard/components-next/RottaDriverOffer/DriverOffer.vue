<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, nextTick, onBeforeUnmount, ref } from 'vue';
import { useAlert } from 'dashboard/composables';
import { copyTextToClipboard } from 'shared/helpers/clipboard';
import { formatMoney, parseMoney } from 'dashboard/helper/driverGroup';
import {
  driverOfferText,
  helpersLine,
  itemLines,
  pickupWindow,
} from 'dashboard/helper/rottaDriverOffer';
import { assemblyPieces } from 'dashboard/helper/rottaAssembly';
import { todayInBrazil } from 'dashboard/helper/rottaPickup';

// The freight as it is offered to a driver, inside its own window: on the left
// what only the team sees and the choices, on the right the text exactly as the
// driver reads it, with the button that copies all of it.
const props = defineProps({
  profile: { type: Object, required: true },
  // What the client signed; before that, the value of the profile counts.
  signedTotal: { type: Number, default: null },
  schedule: { type: Object, default: null },
  cubage: { type: Number, default: null },
});
const driverValue = defineModel('driverValue', { type: String, default: '' });
const helpersValue = defineModel('helpersValue', { type: String, default: '' });

const showAddresses = ref(false);
const offerHelpers = ref(false);
const transportOnly = ref(false);

const money = value => formatMoney(value).replace(/^R\$\s*/, 'R$ ');
const charged = computed(
  () => props.signedTotal || parseMoney(props.profile.budget_value)
);
const paid = computed(() => parseMoney(driverValue.value));
const paidWithHelpers = computed(() => parseMoney(helpersValue.value));
const remains = amount => {
  if (!charged.value || !amount) return null;
  const value = charged.value - amount;
  return {
    negative: value < 0,
    text:
      value < 0
        ? `Passa ${money(-value)} do que foi cobrado`
        : `Fica para a Rotta ${money(value)} (${Math.round((value / charged.value) * 100)}%)`,
  };
};
const left = computed(() => remains(paid.value));
const leftWithHelpers = computed(() => remains(paidWithHelpers.value));

const helpersOrigin = computed(() => Number(props.profile.helpers_origin) || 0);
const helpersDestination = computed(
  () => Number(props.profile.helpers_destination) || 0
);
const helpers = computed(() => helpersOrigin.value + helpersDestination.value);
const services = computed(() => {
  const count = field => assemblyPieces(props.profile[field]).length;
  const pieces = (total, action) =>
    total ? `${action} ${total} ${total === 1 ? 'móvel' : 'móveis'}` : '';
  return [
    helpersLine(helpersOrigin.value, helpersDestination.value),
    pieces(count('disassembly_items'), 'desmontar'),
    pieces(count('assembly_items'), 'montar'),
  ].filter(Boolean);
});

// One or the other: the two prices already have the transport alone in them.
const helpersInput = ref(null);
const toggleHelpers = async () => {
  offerHelpers.value = !offerHelpers.value;
  if (!offerHelpers.value) return;
  transportOnly.value = false;
  await nextTick();
  if (!paidWithHelpers.value) helpersInput.value?.focus();
};
const offering = computed(() => offerHelpers.value && helpers.value > 0);
const toggleTransport = () => {
  transportOnly.value = !transportOnly.value;
  if (transportOnly.value) offerHelpers.value = false;
};

const pickup = computed(() =>
  pickupWindow({
    schedule: props.schedule,
    moveDate: props.profile.move_date,
    collectionWindow: props.profile.collection_window,
  })
);
const text = computed(() =>
  driverOfferText({
    origin: props.profile.origin,
    destination: props.profile.destination,
    originAddress: props.profile.origin_address,
    destinationAddress: props.profile.destination_address,
    window: pickup.value,
    value: driverValue.value,
    valueWithHelpers: helpersValue.value,
    cubage: props.cubage,
    items: props.profile.items,
    helpersOrigin: helpersOrigin.value,
    helpersDestination: helpersDestination.value,
    showAddresses: showAddresses.value,
    offerHelpers: offering.value,
    transportOnly: transportOnly.value,
  })
);
// Bold as the driver sees it, without ever turning the text into HTML.
const pieces = computed(() =>
  text.value.split(/(\*[^*\n]+\*)/).map(part => ({
    bold: /^\*[^*\n]+\*$/.test(part),
    text: part.replace(/^\*([^*\n]+)\*$/, '$1'),
  }))
);

const missing = computed(() =>
  [
    !paid.value && 'valor do motorista',
    offering.value && !paidWithHelpers.value && 'valor com ajudantes',
    !pickup.value && 'data da coleta',
    !props.cubage && 'cubagem',
    !itemLines(props.profile.items).length && 'lista de itens',
    showAddresses.value &&
      !(props.profile.origin_address && props.profile.destination_address) &&
      'endereço completo',
  ].filter(Boolean)
);
const cheaper = computed(
  () =>
    offering.value &&
    paid.value > 0 &&
    paidWithHelpers.value > 0 &&
    paidWithHelpers.value <= paid.value
);
const late = computed(() => pickup.value && pickup.value.end < todayInBrazil());
// A window the text could not turn into dates is left for the person to read.
const unread = computed(() => {
  const written = String(props.profile.collection_window || '').trim();
  if (!written || props.schedule?.starts_on || !pickup.value) return '';
  if (pickup.value.end !== pickup.value.start) return '';
  return /sem flexib|s[óo] no dia/i.test(written) ? '' : written;
});

const copied = ref(false);
let copiedTimer;
const copy = async () => {
  try {
    await copyTextToClipboard(text.value);
    copied.value = true;
    clearTimeout(copiedTimer);
    copiedTimer = setTimeout(() => {
      copied.value = false;
    }, 2000);
    useAlert('Texto copiado. É só colar na conversa com o motorista.');
  } catch {
    useAlert('Não deu para copiar. Selecione o texto e copie com Ctrl+C.');
  }
};
onBeforeUnmount(() => clearTimeout(copiedTimer));
defineExpose({ copy, copied });

const switches = computed(() =>
  [
    {
      key: 'addresses',
      label: 'Mostrar os endereços',
      hint: 'Vão sempre sem o número da casa.',
      on: showAddresses.value,
      toggle: () => {
        showAddresses.value = !showAddresses.value;
      },
    },
    helpers.value > 0 && {
      key: 'helpers',
      label: 'Oferecer a parte dos ajudantes',
      hint: 'O texto vai com dois valores: só o transporte, e o transporte mais os ajudantes.',
      on: offerHelpers.value,
      toggle: toggleHelpers,
    },
    {
      key: 'transport',
      label: 'Só o transporte',
      hint: 'Um valor só, livre de carga e descarga.',
      on: transportOnly.value,
      toggle: toggleTransport,
    },
  ].filter(Boolean)
);
</script>

<template>
  <div class="rotta-fin do">
    <div class="do__side">
      <section class="do__team" aria-label="Valores">
        <div class="do__charged">
          <span>Cobrado do cliente</span>
          <strong>{{ charged ? money(charged) : 'Sem valor' }}</strong>
          <small>
            {{
              services.length ? `Com ${services.join(', ')}` : 'Só transporte'
            }}
          </small>
        </div>
        <div class="do__pay">
          <label for="do-driver-value">
            {{ offering ? 'Pagar só o transporte' : 'Pagar ao motorista' }}
          </label>
          <input
            id="do-driver-value"
            v-model="driverValue"
            type="text"
            inputmode="decimal"
            placeholder="R$ 0,00"
            autocomplete="off"
          />
          <small v-if="left" :class="{ 'is-negative': left.negative }">
            {{ left.text }}
          </small>
          <small v-else class="is-quiet">Muda no texto enquanto digita</small>
        </div>
        <div v-if="offering" class="do__pay do__pay--helpers">
          <label for="do-helpers-value">Pagar com ajudantes</label>
          <input
            id="do-helpers-value"
            ref="helpersInput"
            v-model="helpersValue"
            type="text"
            inputmode="decimal"
            placeholder="R$ 0,00"
            autocomplete="off"
          />
          <small
            v-if="leftWithHelpers"
            :class="{ 'is-negative': leftWithHelpers.negative }"
          >
            {{ leftWithHelpers.text }}
          </small>
          <small v-else class="is-quiet">
            Valor total: transporte mais
            {{ helpersLine(helpersOrigin, helpersDestination) }}
          </small>
        </div>
      </section>

      <ul class="do__switches">
        <li v-for="item in switches" :key="item.key">
          <span :id="`do-${item.key}`">
            {{ item.label }}
            <small>{{ item.hint }}</small>
          </span>
          <button
            type="button"
            role="switch"
            class="do__switch"
            :aria-checked="item.on"
            :aria-labelledby="`do-${item.key}`"
            @click="item.toggle"
          >
            <i aria-hidden="true" />
          </button>
        </li>
      </ul>

      <p v-if="missing.length" class="do__note">
        <span class="i-lucide-circle-alert size-3.5" aria-hidden="true" />
        <span>Falta preencher: {{ missing.join(', ') }}.</span>
      </p>
      <p v-if="cheaper" class="do__note">
        <span class="i-lucide-scale size-3.5" aria-hidden="true" />
        <span>
          O valor com ajudantes precisa ser maior que o do transporte. Confira.
        </span>
      </p>
      <p v-if="late" class="do__note">
        <span class="i-lucide-calendar-x size-3.5" aria-hidden="true" />
        <span>A data da coleta já passou. Confira antes de mandar.</span>
      </p>
      <p v-else-if="unread" class="do__note">
        <span class="i-lucide-calendar-search size-3.5" aria-hidden="true" />
        <span>
          O texto vai com um dia só. Na janela de coleta está escrito: “{{
            unread
          }}”.
        </span>
      </p>
    </div>

    <section class="do__message" aria-label="Texto para o motorista">
      <div class="do__text" tabindex="0" role="region" aria-label="Mensagem">
        <div class="do__bubble">
          <template v-for="(piece, index) in pieces" :key="index">
            <b v-if="piece.bold">{{ piece.text }}</b
            ><template v-else>{{ piece.text }}</template>
          </template>
        </div>
      </div>
      <button
        type="button"
        class="do__copy"
        :class="{ 'is-done': copied }"
        @click="copy"
      >
        <span
          :class="copied ? 'i-lucide-check' : 'i-lucide-copy'"
          class="size-5"
          aria-hidden="true"
        />
        {{ copied ? 'Texto copiado' : 'Copiar texto completo' }}
      </button>
    </section>
  </div>
</template>

<style src="../RottaPayments/tokens.css"></style>

<style scoped>
.do {
  display: grid;
  grid-template-columns: minmax(19rem, 5fr) minmax(0, 6fr);
  height: 100%;
  min-height: 0;
  background: transparent;
}

.do__side {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  min-height: 0;
  padding: 1rem;
  overflow-y: auto;
  scrollbar-width: thin;
}

.do__team {
  overflow: hidden;
  @apply bg-n-solid-1 border border-n-weak;
  border-radius: 0.875rem;
}

.do__team > div {
  padding: 0.75rem 0.875rem;
}

.do__team > div + div {
  @apply border-t border-n-weak;
}

.do__charged span,
.do__pay label {
  display: block;
  margin: 0;
  color: var(--f-ink-2);
  font-size: 0.8125rem;
  font-weight: 500;
  line-height: 1.4;
}

.do__charged strong {
  display: block;
  color: var(--f-ink);
  font-size: 1.375rem;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
  letter-spacing: -0.015em;
  line-height: 1.35;
}

.do__team small {
  display: block;
  color: var(--f-sage);
  font-size: 0.75rem;
  font-weight: 600;
  line-height: 1.4;
}

.do__charged small,
.do__team small.is-quiet {
  color: var(--f-ink-2);
  font-weight: 400;
}

.do__team small.is-negative {
  color: var(--f-brick);
}

/* The global input rule is very specific. */
.do__pay input {
  width: 100% !important;
  height: 2.75rem !important;
  margin: 0.25rem 0 0.3rem !important;
  padding: 0 0.8rem !important;
  @apply text-n-slate-12 bg-n-solid-2 border border-n-weak;
  border-radius: 0.6875rem !important;
  font-size: 1.1875rem !important;
  font-weight: 700 !important;
  font-variant-numeric: tabular-nums;
}

.do__pay input:focus {
  border-color: rgb(var(--brand));
  outline: none;
  box-shadow: 0 0 0 3px rgb(var(--brand) / 0.16);
}

.do__pay--helpers {
  background: var(--f-accent-soft);
  animation: do-open 240ms var(--f-ease, ease-out) both;
}

@keyframes do-open {
  from {
    opacity: 0;
    transform: translateY(-6px);
  }
}

.do__switches {
  margin: 0;
  padding: 0;
  overflow: hidden;
  @apply bg-n-solid-1 border border-n-weak;
  border-radius: 0.75rem;
  list-style: none;
}

.do__switches li {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  justify-content: space-between;
  min-height: 2.75rem;
  padding: 0.45rem 0.65rem 0.45rem 0.75rem;
}

.do__switches li + li {
  @apply border-t border-n-weak;
}

.do__switches li > span {
  @apply text-n-slate-12;
  font-size: 0.8125rem;
  line-height: 1.3;
}

.do__switches small {
  display: block;
  margin-top: 0.125rem;
  color: var(--f-ink-2);
  font-size: 0.6875rem;
}

.do__switch {
  position: relative;
  flex-shrink: 0;
  width: 2.625rem;
  height: 1.625rem;
  padding: 0;
  @apply bg-n-slate-7;
  border: 0;
  border-radius: 999px;
  cursor: pointer;
  transition: background-color 180ms ease;
}

/* The finger needs more room than the switch has. */
.do__switch::after {
  position: absolute;
  inset: -0.55rem -0.5rem;
  content: '';
}

.do__switch i {
  position: absolute;
  top: 0.125rem;
  left: 0.125rem;
  width: 1.375rem;
  height: 1.375rem;
  background: #fff;
  border-radius: 999px;
  box-shadow: 0 1px 3px rgb(0 0 0 / 0.28);
  transition: transform 200ms var(--f-ease, ease-out);
}

.do__switch[aria-checked='true'] {
  background: var(--f-sage-fill);
}

.do__switch[aria-checked='true'] i {
  transform: translateX(1rem);
}

.do__note {
  display: flex;
  gap: 0.4rem;
  align-items: flex-start;
  margin: 0;
  padding: 0.5rem 0.65rem;
  color: var(--f-amber);
  background: var(--f-amber-soft);
  border-radius: 0.625rem;
  font-size: 0.75rem;
  line-height: 1.4;
}

.do__note > .size-3\.5 {
  flex-shrink: 0;
  margin-top: 0.1rem;
}

/* The message as it arrives in the driver's WhatsApp. */
.do__message {
  display: flex;
  flex-direction: column;
  min-width: 0;
  min-height: 0;
  background: var(--rotta-chat-bg, var(--f-field));
  border-inline-start: 1px solid var(--f-line);
}

.do__text {
  flex: 1;
  min-height: 0;
  padding: 1rem;
  overflow-y: auto;
  scrollbar-width: thin;
}

.do__bubble {
  padding: 0.75rem 0.875rem;
  overflow-wrap: anywhere;
  @apply text-n-slate-12 bg-n-solid-1;
  border-radius: 0.25rem 1rem 1rem;
  box-shadow: 0 1px 2px rgb(30 20 10 / 0.14);
  font-size: 0.875rem;
  line-height: 1.5;
  white-space: pre-wrap;
  user-select: text;
}

.do__copy {
  display: flex;
  flex-shrink: 0;
  gap: 0.5rem;
  align-items: center;
  justify-content: center;
  height: 3rem;
  margin: 0.75rem 1rem 1rem;
  color: #fff;
  background: var(--rotta-accent-bottom, #a45730);
  border: 0;
  border-radius: 0.875rem;
  font-size: 0.9375rem;
  font-weight: 600;
  cursor: pointer;
  transition:
    background-color 160ms ease,
    transform 120ms var(--f-ease, ease-out);
}

.do__copy:active {
  transform: scale(0.98);
}

.do__copy.is-done {
  background: #35865f;
}

.do__copy:focus-visible,
.do__switch:focus-visible,
.do__text:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
}

/* One column: the choices, the text, and the button always at hand. */
@container (max-width: 660px) {
  .do {
    display: block;
    height: 100%;
    overflow-y: auto;
  }

  .do__side,
  .do__text {
    overflow: visible;
  }

  .do__message {
    display: block;
    border-inline-start: 0;
    border-block-start: 1px solid var(--f-line);
  }

  .do__copy {
    position: sticky;
    bottom: 0.75rem;
    width: calc(100% - 2rem);
    margin-top: 0;
    box-shadow: 0 8px 22px rgb(30 20 10 / 0.28);
  }
}

@media (prefers-reduced-motion: reduce) {
  .do__copy,
  .do__switch,
  .do__switch i {
    transition: none;
  }

  .do__pay--helpers {
    animation: none;
  }
}
</style>
