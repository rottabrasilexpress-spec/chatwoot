<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, inject, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import { emitter } from 'shared/helpers/mitt';
import { BUS_EVENTS } from 'shared/constants/busEvents';
import { useAlert } from 'dashboard/composables';
import { useStore } from 'dashboard/composables/store';
import { frontendURL } from 'dashboard/helper/URLHelper';
import RottaHubAPI from 'dashboard/api/rottaHub';
import {
  formatBRL,
  profileAmount,
  quoteDay,
  quoteTimeline,
  sameAmount,
} from 'dashboard/helper/rottaQuoteHistory';

// Every quote sent to the client, the newest first, with what changed from one
// to the next. "Usar" only fills the profile's field: saving is still the
// agent's click, and a value already there is never replaced without asking.
const props = defineProps({
  contactId: { type: [Number, String], default: null },
  conversationId: { type: [Number, String], default: null },
  amount: { type: [String, Number], default: '' },
  // Invented quotes, for the notice that teaches this card (NewsDemo.vue).
  sample: { type: Array, default: null },
});
const emit = defineEmits(['use']);

const ALWAYS_OPEN = 2;
// The window of the profile steps aside to show the conversation behind it.
const showConversation = inject('rottaShowConversation', () => {});
const store = useStore();
const router = useRouter();
const history = ref([]);
const pending = ref(null);
const state = ref('idle');
const showAll = ref(false);
const asking = ref(null);

const load = async () => {
  if (props.sample) {
    history.value = props.sample;
    state.value = 'ready';
    return;
  }
  const id = props.contactId;
  if (!id) return;
  state.value = 'loading';
  try {
    const { data } = await RottaHubAPI.quoteHistory(id);
    if (props.contactId !== id) return;
    history.value = data?.quotes || [];
    pending.value = data?.pending || null;
    state.value = 'ready';
  } catch {
    if (props.contactId === id) state.value = 'error';
  }
};
watch(
  () => props.contactId,
  () => {
    history.value = [];
    pending.value = null;
    showAll.value = false;
    asking.value = null;
    load();
  },
  { immediate: true }
);

const timeline = computed(() => quoteTimeline(history.value));
const shown = computed(() =>
  showAll.value ? timeline.value : timeline.value.slice(0, ALWAYS_OPEN)
);
const hidden = computed(() => timeline.value.length - shown.value.length);
const inProfile = computed(() => profileAmount(props.amount, timeline.value));
const isCurrent = price => sameAmount(price.value, inProfile.value.value);

// The same amount in an older quote needs no second button.
const isRepeated = (index, price) =>
  timeline.value
    .slice(0, index)
    .some(entry =>
      entry.prices.some(item => sameAmount(item.value, price.value))
    );

const isVisible = computed(
  () => timeline.value.length > 0 || pending.value || state.value === 'error'
);

const fill = price => {
  asking.value = null;
  emit('use', formatBRL(price.value));
};
const choose = (entry, price) => {
  if (!inProfile.value.value) fill(price);
  else asking.value = { code: entry.code, price };
};

// A long conversation brings its old messages little by little.
const messageOnScreen = async messageId => {
  const find = () => document.getElementById(`message${messageId}`);
  for (let tries = 0; !find() && tries < 24; tries += 1) {
    // eslint-disable-next-line no-await-in-loop
    await new Promise(resolve => {
      setTimeout(resolve, 250);
    });
  }
  return Boolean(find());
};

const goToMessage = async entry => {
  const { messageId } = entry;
  showConversation();
  if (String(entry.conversationId) !== String(props.conversationId)) {
    const accountId = store.getters.getCurrentAccountId;
    await router.push({
      path: frontendURL(
        `accounts/${accountId}/conversations/${entry.conversationId}`
      ),
      query: { messageId },
    });
    return;
  }
  if (await messageOnScreen(messageId))
    emitter.emit(BUS_EVENTS.SCROLL_TO_MESSAGE, { messageId });
  else
    useAlert(
      'A conversa ainda está carregando as mensagens antigas. Clique de novo daqui a pouco.'
    );
};
</script>

<template>
  <section
    v-if="isVisible"
    class="rotta-fin qt"
    aria-labelledby="rotta-quotes-title"
  >
    <header class="qt__head">
      <h4 id="rotta-quotes-title">Orçamentos enviados</h4>
      <span v-if="timeline.length" class="qt__count">
        {{ timeline.length }}
      </span>
    </header>

    <p v-if="state === 'error'" class="qt__error" role="status">
      Não consegui ler a calculadora agora.
      <button type="button" class="qt__link" @click="load">
        Tentar de novo
      </button>
    </p>

    <p
      v-if="timeline.length && inProfile.value && !inProfile.known"
      class="qt__note"
    >
      <span class="i-lucide-info size-3.5" aria-hidden="true" />
      <span>
        No perfil está {{ formatBRL(inProfile.value) }}, valor que não está em
        nenhum orçamento enviado.
      </span>
    </p>

    <ol class="qt__list">
      <li v-if="pending" class="qt__row is-pending">
        <span class="qt__dot" aria-hidden="true" />
        <div class="qt__body">
          <div class="qt__top">
            <strong>
              {{
                pending.kind === 'discount'
                  ? 'Pedido de desconto'
                  : 'Orçamento novo'
              }}
              esperando aprovação
            </strong>
            <time :datetime="pending.at">{{ quoteDay(pending.at) }}</time>
          </div>
          <p class="qt__quiet">
            O valor aparece aqui depois de aprovado e enviado.
          </p>
        </div>
      </li>

      <li
        v-for="(entry, index) in shown"
        :key="entry.code"
        class="qt__row"
        :class="{ 'is-latest': index === 0 }"
      >
        <span class="qt__dot" aria-hidden="true" />
        <div class="qt__body">
          <div class="qt__top">
            <strong>{{ entry.title }}</strong>
            <span
              v-if="entry.outcome"
              class="qt__delta"
              :class="`is-${entry.outcome.tone}`"
            >
              <span
                class="size-3"
                :class="{
                  'i-lucide-arrow-up': entry.outcome.tone === 'up',
                  'i-lucide-arrow-down': entry.outcome.tone === 'down',
                  'i-lucide-equal': entry.outcome.tone === 'same',
                }"
                aria-hidden="true"
              />
              {{ entry.outcome.text }}
            </span>
            <time :datetime="entry.at">{{ quoteDay(entry.at) }}</time>
          </div>

          <div class="qt__prices">
            <div
              v-for="(price, priceIndex) in entry.prices"
              :key="price.value"
              class="qt__price"
              :class="{ 'is-main': index === 0 && priceIndex === 0 }"
            >
              <span class="qt__money">{{ formatBRL(price.value) }}</span>
              <span v-if="price.label" class="qt__label">
                {{ price.label }}
              </span>
              <span
                v-if="isCurrent(price) && !isRepeated(index, price)"
                class="qt__current"
              >
                <span class="i-lucide-check size-3" aria-hidden="true" />
                No perfil
              </span>
              <button
                v-else-if="!isRepeated(index, price)"
                type="button"
                class="qt__use"
                :aria-label="`Usar ${formatBRL(price.value)} no perfil`"
                @click="choose(entry, price)"
              >
                Usar<span class="qt__wide">&nbsp;este valor</span>
              </button>
            </div>
          </div>

          <div
            v-if="asking?.code === entry.code"
            class="qt__confirm"
            role="alertdialog"
            :aria-label="`Trocar o valor do perfil por ${formatBRL(asking.price.value)}`"
          >
            <span>
              Trocar {{ formatBRL(inProfile.value) }} por
              {{ formatBRL(asking.price.value) }} no perfil?
              <template v-if="index > 0">
                Este não é o último orçamento enviado.
              </template>
            </span>
            <span class="qt__confirm-actions">
              <button type="button" class="fin-btn" @click="asking = null">
                Cancelar
              </button>
              <button
                type="button"
                class="fin-btn is-main"
                @click="fill(asking.price)"
              >
                Trocar
              </button>
            </span>
          </div>

          <p v-if="entry.outcome?.note || entry.asked" class="qt__quiet">
            {{
              [
                entry.asked && `Cliente pediu ${entry.asked}`,
                entry.outcome?.note,
              ]
                .filter(Boolean)
                .join(' · ')
            }}
          </p>

          <p v-if="entry.pasted" class="qt__quiet">
            Colado na conversa, sem passar pela calculadora.
          </p>

          <ul v-if="entry.lines.length" class="qt__changes">
            <li
              v-for="(line, lineIndex) in entry.lines"
              :key="lineIndex"
              :class="`is-${line.tone}`"
            >
              <span
                class="qt__icon size-3.5"
                :class="line.icon"
                aria-hidden="true"
              />
              <span>
                <b v-if="line.label">{{ line.label }}:</b>
                {{ line.items.join(', ') }}
              </span>
            </li>
          </ul>

          <div class="qt__foot">
            <button
              v-if="entry.messageId"
              type="button"
              class="qt__link"
              @click="goToMessage(entry)"
            >
              <span
                class="i-lucide-message-circle size-3.5"
                aria-hidden="true"
              />
              Ver na conversa
            </button>
            <details v-if="entry.items.length" class="qt__items">
              <summary>
                {{ entry.items.length }}
                {{ entry.items.length === 1 ? 'item' : 'itens' }}
                <template v-if="entry.cubage">
                  ·
                  {{
                    entry.cubage.toLocaleString('pt-BR', {
                      maximumFractionDigits: 2,
                    })
                  }}
                  m³
                </template>
              </summary>
              <p v-if="entry.vehicle" class="qt__quiet">{{ entry.vehicle }}</p>
              <ul>
                <li v-for="(item, itemIndex) in entry.items" :key="itemIndex">
                  <span>{{ item.quantity }}×</span>{{ item.name }}
                </li>
                <li
                  v-for="service in entry.services"
                  :key="service"
                  class="is-service"
                >
                  <span class="i-lucide-wrench size-3" aria-hidden="true" />
                  {{ service }}
                </li>
              </ul>
            </details>
          </div>
        </div>
      </li>
    </ol>

    <button
      v-if="hidden || showAll"
      type="button"
      class="fin-btn qt__more"
      :aria-expanded="showAll"
      @click="showAll = !showAll"
    >
      {{
        showAll
          ? 'Mostrar só os últimos'
          : hidden === 1
            ? 'Ver o orçamento anterior'
            : `Ver os ${hidden} orçamentos anteriores`
      }}
    </button>
  </section>
</template>

<style src="../RottaPayments/tokens.css"></style>

<style scoped>
.qt {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  padding: 0.75rem;
  @apply bg-n-solid-2 border border-n-weak;
  border-radius: 0.875rem;
}

.qt__head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  min-height: 1.75rem;
}

.qt__head h4 {
  margin: 0;
  @apply text-n-slate-12;
  font-size: 0.8125rem;
  font-weight: 600;
}

.qt__count {
  min-width: 1.5rem;
  padding: 0.15rem 0.5rem;
  @apply text-n-slate-11 bg-n-alpha-2;
  border-radius: 999px;
  font-size: 0.6875rem;
  font-weight: 600;
  text-align: center;
}

.qt__note,
.qt__error {
  display: flex;
  align-items: flex-start;
  gap: 0.4rem;
  margin: 0;
  padding: 0.5rem 0.65rem;
  color: var(--f-amber);
  background: var(--f-amber-soft);
  border-radius: 0.625rem;
  font-size: 0.75rem;
  line-height: 1.4;
}

.qt__note > .size-3\.5 {
  flex-shrink: 0;
  margin-top: 0.1rem;
}

.qt__error {
  flex-wrap: wrap;
  align-items: center;
}

.qt__list {
  display: flex;
  flex-direction: column;
  margin: 0;
  padding: 0;
  list-style: none;
}

/* The line that joins the dots stops at the last quote shown. */
.qt__row {
  position: relative;
  display: grid;
  grid-template-columns: 0.625rem minmax(0, 1fr);
  gap: 0.75rem;
  padding-bottom: 1rem;
}

.qt__row:last-child {
  padding-bottom: 0;
}

.qt__row:not(:last-child)::before {
  position: absolute;
  top: 1.1rem;
  bottom: -0.3rem;
  left: calc(0.3125rem - 0.5px);
  width: 1px;
  content: '';
  background: var(--f-line);
}

.qt__dot {
  width: 0.625rem;
  height: 0.625rem;
  margin-top: 0.3rem;
  background: var(--f-ink-3);
  border-radius: 999px;
}

.qt__row.is-latest .qt__dot {
  background: var(--f-accent);
  box-shadow: 0 0 0 3px var(--f-accent-soft);
}

.qt__row.is-pending .qt__dot {
  background: transparent;
  border: 2px solid var(--f-amber);
}

.qt__body {
  display: flex;
  flex-direction: column;
  gap: 0.375rem;
  min-width: 0;
}

.qt__top {
  display: flex;
  flex-wrap: wrap;
  align-items: baseline;
  gap: 0 0.75rem;
}

.qt__top time {
  margin-inline-start: auto;
}

.qt__top strong {
  @apply text-n-slate-12;
  font-size: 0.8125rem;
  font-weight: 600;
}

.qt__top time,
.qt__quiet {
  color: var(--f-ink-2);
  font-size: 0.75rem;
}

.qt__quiet {
  margin: 0;
}

.qt__prices {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem 1.75rem;
}

.qt__price {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.25rem 0.5rem;
}

.qt__money {
  @apply text-n-slate-12;
  font-size: 0.875rem;
  font-weight: 650;
}

.qt__price.is-main .qt__money {
  font-size: 1.1875rem;
  font-weight: 700;
  letter-spacing: -0.01em;
}

.qt__label {
  color: var(--f-ink-2);
  font-size: 0.75rem;
}

.qt__use,
.qt__current {
  display: inline-flex;
  align-items: center;
  min-height: 1.625rem;
  padding: 0 0.7rem;
  border-radius: 999px;
  font-size: 0.75rem;
  font-weight: 600;
}

.qt__use {
  color: var(--f-accent);
  background: var(--f-accent-soft);
  border: 0;
  cursor: pointer;
  transition:
    background-color 150ms ease,
    transform 120ms var(--f-ease);
}

.qt__use:hover {
  background: rgb(var(--rotta-accent-rgb, 176 98 58) / 0.2);
}

.qt__use:active {
  transform: scale(0.97);
}

.qt__current {
  gap: 0.25rem;
  padding: 0;
  color: var(--f-sage);
}

.qt__confirm {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
  padding: 0.6rem 0.7rem;
  @apply bg-n-solid-1 text-n-slate-12;
  border-radius: 0.75rem;
  box-shadow:
    0 0 0 1px var(--f-line),
    0 8px 22px rgb(40 25 10 / 0.14);
  font-size: 0.78rem;
  line-height: 1.4;
  animation: qt-in 160ms var(--f-ease);
}

.qt__confirm-actions {
  display: flex;
  gap: 0.375rem;
  margin-inline-start: auto;
}

@keyframes qt-in {
  from {
    opacity: 0;
    transform: scale(0.98);
  }
}

.qt__delta {
  display: inline-flex;
  align-items: center;
  gap: 0.25rem;
  color: var(--f-ink);
  font-size: 0.75rem;
  font-weight: 600;
}

.qt__changes {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
  margin: 0;
  padding: 0;
  list-style: none;
}

.qt__changes li {
  display: grid;
  grid-template-columns: 0.875rem minmax(0, 1fr);
  gap: 0.4rem;
  @apply text-n-slate-12;
  font-size: 0.75rem;
  line-height: 1.45;
  overflow-wrap: anywhere;
}

.qt__changes b {
  font-weight: 600;
}

.qt__icon {
  margin-top: 0.1rem;
  color: var(--f-ink-3);
}

.is-in .qt__icon,
.is-pickup .qt__icon {
  color: var(--f-sage);
}

.is-out .qt__icon,
.is-delivery .qt__icon {
  color: var(--f-brick);
}

.qt__foot {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 0.25rem 1rem;
}

.qt__link,
.qt__items summary {
  display: inline-flex;
  align-items: center;
  gap: 0.3rem;
  min-height: 1.5rem;
  padding: 0;
  font-size: 0.75rem;
  font-weight: 600;
  cursor: pointer;
}

.qt__link {
  color: var(--f-accent);
  background: transparent;
  border: 0;
}

.qt__error .qt__link {
  color: inherit;
  text-decoration: underline;
  text-underline-offset: 2px;
}

.qt__link:hover {
  text-decoration: underline;
  text-underline-offset: 2px;
}

.qt__items {
  min-width: 0;
}

.qt__items[open] {
  flex-basis: 100%;
}

.qt__items summary {
  color: var(--f-ink-2);
  list-style: none;
}

.qt__items summary::-webkit-details-marker {
  display: none;
}

.qt__items summary::after {
  content: '›';
  font-size: 0.95rem;
  transition: transform 150ms ease;
}

.qt__items[open] summary::after {
  transform: rotate(90deg);
}

.qt__items ul {
  max-height: 13rem;
  margin: 0.25rem 0 0;
  padding: 0.35rem 0.6rem;
  overflow: auto;
  @apply bg-n-alpha-1;
  border-radius: 0.625rem;
  list-style: none;
}

.qt__items li {
  display: flex;
  gap: 0.4rem;
  padding: 0.2rem 0;
  @apply text-n-slate-12;
  font-size: 0.75rem;
}

.qt__items li > span {
  flex-shrink: 0;
  min-width: 1.5rem;
  color: var(--f-ink-2);
}

.qt__items .is-service > span {
  min-width: 0.875rem;
  margin-top: 0.15rem;
}

.qt__more {
  align-self: flex-start;
}

.qt button:focus-visible,
.qt summary:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 2px;
  border-radius: 0.5rem;
}

@container (max-width: 34rem) {
  .qt__wide {
    display: none;
  }

  .qt__top time {
    flex-basis: 100%;
    margin-inline-start: 0;
  }

  .qt__prices {
    flex-direction: column;
  }

  .qt__use,
  .qt__current {
    margin-inline-start: auto;
  }
}

@media (pointer: coarse) {
  .qt__use,
  .qt__link,
  .qt__items summary {
    min-height: 2.75rem;
  }

  .qt__use {
    padding: 0 1rem;
  }
}

@media (prefers-reduced-motion: reduce) {
  .qt * {
    transition: none;
    animation: none;
  }
}
</style>
