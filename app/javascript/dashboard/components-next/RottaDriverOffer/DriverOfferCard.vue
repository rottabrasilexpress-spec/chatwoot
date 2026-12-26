<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onBeforeUnmount, ref } from 'vue';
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

// The freight as it is offered to a driver: on the left what only the team
// sees (what the client pays, the services and what is left), then the text to
// copy, which follows every field of the profile while it is typed.
const props = defineProps({
  profile: { type: Object, required: true },
  // What the client signed; before that, the value of the profile counts.
  signedTotal: { type: Number, default: null },
  schedule: { type: Object, default: null },
  cubage: { type: Number, default: null },
});
const driverValue = defineModel('driverValue', { type: String, default: '' });

const showAddresses = ref(false);
const offerHelpers = ref(false);
const transportOnly = ref(false);

const money = value => formatMoney(value).replace(/^R\$\s*/, 'R$ ');
const charged = computed(
  () => props.signedTotal || parseMoney(props.profile.budget_value)
);
const paid = computed(() => parseMoney(driverValue.value));
const left = computed(() => {
  if (!charged.value || !paid.value) return null;
  const value = charged.value - paid.value;
  return { value, percent: Math.round((value / charged.value) * 100) };
});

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

// One or the other: a driver who only drives cannot be the helper.
const toggleHelpers = () => {
  offerHelpers.value = !offerHelpers.value;
  if (offerHelpers.value) transportOnly.value = false;
};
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
    cubage: props.cubage,
    items: props.profile.items,
    helpersOrigin: helpersOrigin.value,
    helpersDestination: helpersDestination.value,
    showAddresses: showAddresses.value,
    offerHelpers: offerHelpers.value && helpers.value > 0,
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
    !pickup.value && 'data da coleta',
    !props.cubage && 'cubagem',
    !itemLines(props.profile.items).length && 'lista de itens',
    showAddresses.value &&
      !(props.profile.origin_address && props.profile.destination_address) &&
      'endereço completo',
  ].filter(Boolean)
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
      hint: 'O motorista ajuda a carregar ou contrata os ajudantes. Some isso no valor dele.',
      on: offerHelpers.value,
      toggle: toggleHelpers,
    },
    {
      key: 'transport',
      label: 'Só o transporte',
      hint: 'Livre de carga e descarga.',
      on: transportOnly.value,
      toggle: toggleTransport,
    },
  ].filter(Boolean)
);
</script>

<template>
  <section class="rotta-fin do" aria-labelledby="do-title">
    <header class="do__head">
      <h4 id="do-title">Resumo do frete para o motorista</h4>
      <button
        type="button"
        class="do__copy"
        :class="{ 'is-done': copied }"
        @click="copy"
      >
        <span
          :class="copied ? 'i-lucide-check' : 'i-lucide-copy'"
          class="size-4"
          aria-hidden="true"
        />
        {{ copied ? 'Copiado' : 'Copiar texto' }}
      </button>
    </header>

    <dl class="do__team">
      <div>
        <dt>Cobrado do cliente</dt>
        <dd class="do__money">{{ charged ? money(charged) : 'Sem valor' }}</dd>
        <dd class="do__services">
          {{ services.length ? `Com ${services.join(', ')}` : 'Só transporte' }}
        </dd>
      </div>
      <div>
        <dt><label for="do-driver-value">Pagar ao motorista</label></dt>
        <dd>
          <input
            id="do-driver-value"
            v-model="driverValue"
            type="text"
            inputmode="decimal"
            placeholder="R$ 0,00"
            autocomplete="off"
          />
        </dd>
        <dd
          v-if="left"
          class="do__left"
          :class="{ 'is-negative': left.value < 0 }"
        >
          {{
            left.value < 0
              ? `Passa ${money(-left.value)} do que foi cobrado`
              : `Fica para a Rotta ${money(left.value)} (${left.percent}%)`
          }}
        </dd>
        <dd v-else class="do__services">Muda no texto enquanto você digita</dd>
      </div>
    </dl>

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

    <div
      class="do__text"
      tabindex="0"
      role="region"
      aria-label="Texto para o motorista"
    >
      <template v-for="(piece, index) in pieces" :key="index">
        <b v-if="piece.bold">{{ piece.text }}</b
        ><template v-else>{{ piece.text }}</template>
      </template>
    </div>
  </section>
</template>

<style src="../RottaPayments/tokens.css"></style>

<style scoped>
.do {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  padding: 0.75rem;
  @apply bg-n-solid-2 border border-n-weak;
  border-radius: 0.875rem;
}

.do__head {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  justify-content: space-between;
}

.do__head h4 {
  margin: 0;
  @apply text-n-slate-12;
  font-size: 0.8125rem;
  font-weight: 600;
}

.do__copy {
  display: inline-flex;
  flex-shrink: 0;
  gap: 0.375rem;
  align-items: center;
  height: 2rem;
  padding: 0 0.875rem;
  color: #fff;
  background: var(--rotta-accent-bottom, #a45730);
  border: 0;
  border-radius: 999px;
  font-size: 0.75rem;
  font-weight: 600;
  cursor: pointer;
  transition: transform 120ms var(--f-ease, ease-out);
}

.do__copy:active {
  transform: scale(0.97);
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

.do__team {
  display: grid;
  grid-template-columns: repeat(auto-fit, minmax(13rem, 1fr));
  gap: 0.75rem;
  margin: 0;
}

.do__team dt,
.do__team label {
  margin: 0;
  color: var(--f-ink-2);
  font-size: 0.75rem;
  font-weight: 500;
  line-height: 1.4;
}

.do__team label {
  display: block;
}

.do__team dd {
  margin: 0;
}

.do__money {
  display: flex;
  align-items: center;
  height: 2.375rem;
  color: var(--f-ink);
  font-size: 1.1875rem;
  font-weight: 700;
  font-variant-numeric: tabular-nums;
  letter-spacing: -0.015em;
}

.do__services,
.do__left {
  color: var(--f-ink-2);
  font-size: 0.75rem;
  line-height: 1.4;
}

.do__left {
  color: var(--f-sage);
  font-weight: 600;
}

.do__left.is-negative {
  color: var(--f-brick);
}

/* The global input rule is very specific. */
.do__team input {
  width: 100% !important;
  height: 2.375rem !important;
  margin: 0 0 0.125rem !important;
  padding: 0 0.7rem !important;
  @apply text-n-slate-12 bg-n-solid-1 border border-n-weak;
  border-radius: 0.625rem !important;
  font-size: 1.0625rem !important;
  font-weight: 700 !important;
  font-variant-numeric: tabular-nums;
}

.do__team input:focus {
  border-color: rgb(var(--brand));
  outline: none;
  box-shadow: 0 0 0 3px rgb(var(--brand) / 0.16);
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
.do__text {
  max-height: 22rem;
  padding: 0.75rem 0.875rem;
  overflow-y: auto;
  overflow-wrap: anywhere;
  @apply text-n-slate-12 bg-n-solid-1 border border-n-weak;
  border-radius: 0.875rem;
  font-size: 0.8125rem;
  line-height: 1.5;
  white-space: pre-wrap;
  user-select: text;
}

@media (pointer: coarse) {
  .do__copy {
    height: 2.75rem;
  }

  .do__team input {
    height: 2.75rem !important;
  }
}

@media (prefers-reduced-motion: reduce) {
  .do__copy,
  .do__switch,
  .do__switch i {
    transition: none;
  }
}
</style>
