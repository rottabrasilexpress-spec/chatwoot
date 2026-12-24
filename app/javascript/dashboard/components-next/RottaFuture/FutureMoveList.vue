<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import Avatar from 'dashboard/components-next/avatar/Avatar.vue';
import FutureMoveActions from './FutureMoveActions.vue';
import MoveLeaf from './MoveLeaf.vue';
import {
  futureMove,
  futureMoveRevision,
} from 'dashboard/composables/useFutureMove';
import {
  distance,
  moveReason,
  moveTitle,
  nextStep,
} from 'dashboard/helper/rottaFutureMove';
import { todayInBrazil } from 'dashboard/helper/rottaPickup';
import { shortPlace } from 'dashboard/helper/rottaRoute';

// Everyone waiting for their date, the next message first.
const props = defineProps({
  search: { type: String, default: '' },
});
const emit = defineEmits(['open']);

const FIRST_ROWS = 5;
const REFRESH_MS = 60000;
const rows = ref([]);
const state = ref('loading');
const open = ref(false);
const showAll = ref(false);
const today = ref(todayInBrazil());
let timer = null;

const plain = value =>
  String(value || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase();
const found = computed(() => {
  const query = plain(props.search).trim();
  if (!query) return rows.value;
  const digits = query.replace(/\D/g, '');
  return rows.value.filter(
    row =>
      plain(
        [row.customer_name, row.origin, row.destination, moveTitle(row)].join(
          ' '
        )
      ).includes(query) ||
      (digits.length >= 4 &&
        String(row.phone || '')
          .replace(/\D/g, '')
          .includes(digits))
  );
});
const shown = computed(() =>
  showAll.value ? found.value : found.value.slice(0, FIRST_ROWS)
);
const attention = computed(
  () => rows.value.filter(row => row.status === 'failed').length
);
const isOpen = computed(() => open.value || Boolean(props.search.trim()));

const places = row =>
  [row.origin, row.destination].map(shortPlace).filter(Boolean).join(' → ');

const load = async () => {
  if (document.hidden) return;
  try {
    rows.value = await futureMove.list();
    today.value = todayInBrazil();
    state.value = 'ready';
  } catch {
    if (!rows.value.length) state.value = 'error';
  }
};
watch(futureMoveRevision, load);
onMounted(() => {
  load();
  timer = setInterval(load, REFRESH_MS);
});
onBeforeUnmount(() => clearInterval(timer));
</script>

<template>
  <section class="rotta-fin fml" aria-labelledby="rotta-future-list">
    <button
      type="button"
      class="fml__head"
      :aria-expanded="isOpen"
      @click="open = !open"
    >
      <span class="fml__icon" aria-hidden="true">
        <span class="i-lucide-calendar-clock size-4" />
      </span>
      <span class="fml__title">
        <strong id="rotta-future-list">Mudança futura</strong>
        <small>
          {{
            state === 'error'
              ? 'Não consegui ler a fila agora.'
              : 'Clientes esperando a data deles'
          }}
        </small>
      </span>
      <span v-if="attention" class="fml__alert">
        {{ attention }} para conferir
      </span>
      <span class="fml__count">{{ rows.length }}</span>
      <span
        class="fml__chevron i-lucide-chevron-down size-4"
        :class="{ 'is-open': isOpen }"
        aria-hidden="true"
      />
    </button>

    <div v-if="isOpen" class="fml__body">
      <p v-if="state === 'loading'" class="fml__quiet">Lendo a fila…</p>
      <p v-else-if="state === 'error'" class="fml__quiet">
        <button type="button" class="fin-btn" @click="load">
          Tentar de novo
        </button>
      </p>
      <p v-else-if="!found.length" class="fml__quiet">
        {{
          rows.length
            ? 'Ninguém com esse nome na Mudança futura.'
            : 'Ninguém por aqui ainda. Quem deixar a mudança para mais pra frente entra sozinho, ou coloque a etiqueta Mudança futura.'
        }}
      </p>
      <ul v-else>
        <li v-for="row in shown" :key="row.conversation_id">
          <MoveLeaf
            :date="row.date || ''"
            :precision="row.precision || 'none'"
          />
          <div class="fml__client">
            <button type="button" @click="emit('open', row)">
              <Avatar
                :name="row.customer_name || 'Cliente'"
                :src="row.thumbnail"
                :size="22"
                rounded-full
              />
              <strong>{{ row.customer_name || row.phone }}</strong>
            </button>
            <span v-if="places(row)">{{ places(row) }}</span>
            <span class="fml__quiet">
              {{ moveTitle(row)
              }}<template v-if="row.date"
                >, {{ distance(row.date, today, row.precision) }}</template
              >. {{ moveReason(row) }}
            </span>
          </div>
          <p class="fml__step" :class="`is-${nextStep(row, today).tone}`">
            {{ nextStep(row, today).text }}
          </p>
          <FutureMoveActions :row="row" class="fml__actions" />
        </li>
      </ul>
      <button
        v-if="found.length > FIRST_ROWS"
        type="button"
        class="fin-btn fml__more"
        @click="showAll = !showAll"
      >
        {{ showAll ? 'Mostrar menos' : `Ver os ${found.length} clientes` }}
      </button>
    </div>
  </section>
</template>

<style src="../RottaPayments/tokens.css"></style>

<style src="./future.css"></style>

<style scoped>
.fml {
  overflow: hidden;
  container-type: inline-size;
  @apply bg-n-solid-2 border border-n-weak;
  border-radius: 0.875rem;
}

.fml__head {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  width: 100%;
  min-height: 3.5rem;
  padding: 0.5rem 0.875rem;
  color: var(--f-ink);
  text-align: start;
  background: transparent;
  border: 0;
}

.fml__head:hover {
  background: var(--f-field);
}

.fml__icon {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 2rem;
  height: 2rem;
  color: #fff;
  background: var(--rotta-accent-bottom, #a45730);
  border-radius: 0.6rem;
}

.fml__title {
  display: flex;
  flex: 1;
  flex-direction: column;
  min-width: 0;
}

.fml__title strong {
  font-size: 0.875rem;
  font-weight: 600;
}

.fml__title small,
.fml__quiet {
  color: var(--f-ink-2);
  font-size: 0.75rem;
}

.fml__count {
  font-size: 1.0625rem;
  font-weight: 650;
}

.fml__alert {
  padding: 0.15rem 0.55rem;
  color: var(--f-brick);
  font-size: 0.75rem;
  font-weight: 600;
  background: var(--f-brick-soft);
  border-radius: 999px;
}

.fml__chevron {
  color: var(--f-ink-3);
  transition: transform 180ms var(--f-ease);
}

.fml__chevron.is-open {
  transform: rotate(180deg);
}

.fml__body {
  padding: 0 0.875rem 0.875rem;
}

.fml__body > .fml__quiet {
  margin: 0;
  padding: 0.5rem 0;
}

.fml ul {
  margin: 0;
  padding: 0;
  list-style: none;
}

.fml li {
  display: grid;
  grid-template-columns: 3rem minmax(12rem, 1.3fr) minmax(10rem, 1fr) auto;
  gap: 0.25rem 0.875rem;
  align-items: center;
  padding: 0.75rem 0;
  border-top: 1px solid var(--f-line);
}

.fml__client {
  display: flex;
  flex-direction: column;
  gap: 0.1rem;
  min-width: 0;
  color: var(--f-ink);
  font-size: 0.78rem;
  overflow-wrap: anywhere;
}

.fml__client button {
  display: inline-flex;
  gap: 0.4rem;
  align-items: center;
  align-self: flex-start;
  padding: 0;
  color: var(--f-ink);
  font-size: 0.8438rem;
  text-align: start;
  background: transparent;
  border: 0;
}

.fml__client button:hover strong {
  text-decoration: underline;
  text-underline-offset: 2px;
}

.fml__step {
  margin: 0;
  color: var(--f-ink);
  font-size: 0.78rem;
  line-height: 1.4;
}

.fml__step.is-wait {
  color: var(--f-amber);
}

.fml__step.is-problem {
  color: var(--f-brick);
}

.fml__more {
  margin-top: 0.25rem;
}

.fml button:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: -2px;
  border-radius: 0.5rem;
}

@container (max-width: 60rem) {
  .fml li {
    grid-template-columns: 3rem minmax(0, 1fr);
    align-items: start;
  }

  .fml__step,
  .fml__actions {
    grid-column: 2;
  }
}

@container (max-width: 28rem) {
  .fml__alert {
    display: none;
  }

  .fml__step,
  .fml__actions {
    grid-column: 1 / -1;
  }
}

@media (prefers-reduced-motion: reduce) {
  .fml__chevron {
    transition: none;
  }
}
</style>
