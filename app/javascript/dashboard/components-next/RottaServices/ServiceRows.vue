<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, ref } from 'vue';
import ServiceConfirm from './ServiceConfirm.vue';
import {
  SERVICES,
  hasServices,
  servicePieces,
} from 'dashboard/helper/rottaServices';

// The services in the contract, to put in or take out one by one or all at
// once. Values by profile key, as in the move profile.
const props = defineProps({
  values: { type: Object, required: true },
  // { key: text } of what is different from what the hub has.
  before: { type: Object, default: () => ({}) },
  // Lists the hub counts as contracted without naming any furniture.
  unnamed: { type: Array, default: () => [] },
  note: { type: String, default: '' },
});
const emit = defineEmits(['change']);

const ask = ref(null);
const rows = computed(() =>
  SERVICES.map(service => ({
    ...service,
    count: Number(props.values[service.key]) || 0,
    pieces:
      service.kind === 'list' ? servicePieces(props.values[service.key]) : [],
    isUnnamed: props.unnamed.includes(service.key),
  }))
);
const canClear = computed(
  () => hasServices(props.values) || props.unnamed.length > 0
);
const confirm = patch => {
  ask.value = null;
  emit('change', patch);
};
</script>

<template>
  <div class="svr">
    <div
      v-for="row in rows"
      :key="row.key"
      class="svr__row"
      :class="{ 'is-list': row.kind === 'list' }"
      :data-service="row.key"
    >
      <span class="svr__label">{{ row.label }}</span>
      <div class="svr__value">
        <span v-if="row.kind === 'count'" class="svr__stepper">
          <button
            type="button"
            :aria-label="`Tirar um: ${row.label}`"
            :disabled="!row.count"
            @click="ask = { kind: 'count', key: row.key, count: row.count - 1 }"
          >
            <span class="i-lucide-minus size-3.5" aria-hidden="true" />
          </button>
          <output>{{ row.count }}</output>
          <button
            type="button"
            :aria-label="`Pôr mais um: ${row.label}`"
            @click="ask = { kind: 'count', key: row.key, count: row.count + 1 }"
          >
            <span class="i-lucide-plus size-3.5" aria-hidden="true" />
          </button>
        </span>
        <button
          v-if="row.kind === 'count' && row.count > 1"
          type="button"
          class="svr__link"
          @click="ask = { kind: 'count', key: row.key, count: 0 }"
        >
          Tirar
        </button>
        <template v-if="row.kind === 'list'">
          <ul v-if="row.pieces.length">
            <li v-for="(piece, index) in row.pieces" :key="piece.line">
              <button
                type="button"
                class="svr__name"
                title="Mudar nome ou quantidade"
                @click="ask = { kind: 'edit', key: row.key, index }"
              >
                <b v-if="piece.quantity > 1">{{ piece.quantity }}×</b>
                {{ piece.name }}
              </button>
              <button
                type="button"
                class="svr__out"
                :aria-label="`Tirar ${piece.name} da ${row.noun}`"
                title="Tirar da lista"
                @click="ask = { kind: 'remove', key: row.key, index }"
              >
                <span class="i-lucide-x size-3.5" aria-hidden="true" />
              </button>
            </li>
          </ul>
          <p v-else :class="{ 'is-unnamed': row.isUnnamed }">
            {{
              row.isUnnamed
                ? `Tem ${row.noun}, mas falta dizer os móveis`
                : `Sem ${row.noun}`
            }}
          </p>
          <span class="svr__actions">
            <button
              type="button"
              class="svr__link"
              @click="ask = { kind: 'add', key: row.key }"
            >
              <span class="i-lucide-plus size-3.5" aria-hidden="true" />
              Colocar móvel
            </button>
            <button
              v-if="row.pieces.length > 1 || row.isUnnamed"
              type="button"
              class="svr__link is-out"
              @click="ask = { kind: 'none', key: row.key }"
            >
              Deixar sem {{ row.noun }}
            </button>
          </span>
        </template>
        <small v-if="before[row.key]" class="svr__before">
          Antes: {{ before[row.key] }}
        </small>
      </div>
    </div>
    <div v-if="canClear" class="svr__foot">
      <span>O cliente desistiu dos serviços?</span>
      <button
        type="button"
        class="fin-btn svr__clear"
        @click="ask = { kind: 'clear' }"
      >
        Tirar todos os serviços
      </button>
    </div>
    <ServiceConfirm
      v-if="ask"
      :ask="ask"
      :values="values"
      :note="note"
      @confirm="confirm"
      @cancel="ask = null"
    />
  </div>
</template>

<style scoped>
.svr__row {
  display: grid;
  grid-template-columns: 9.5rem minmax(0, 1fr);
  gap: 0.25rem 0.75rem;
  align-items: center;
  padding: 0.5rem 0.875rem;
}

.svr__row + .svr__row,
.svr__foot {
  box-shadow: inset 0 1px 0 var(--f-line);
}

.svr__row.is-list {
  align-items: start;
}

.svr__label {
  font-size: 0.8125rem;
  font-weight: 500;
  line-height: 1.3;
  color: var(--f-ink-2);
}

.is-list .svr__label {
  padding-top: 0.45rem;
}

.svr__value {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem 0.75rem;
  align-items: center;
  min-width: 0;
}

.svr__value ul {
  display: flex;
  flex: 1 1 100%;
  flex-wrap: wrap;
  gap: 0.375rem;
  padding: 0;
  margin: 0;
  list-style: none;
}

.svr__value li {
  display: inline-flex;
  align-items: center;
  max-width: 100%;
  background: var(--f-field);
  border-radius: 0.625rem;
}

.svr__name {
  min-width: 0;
  min-height: 2rem;
  padding: 0.25rem 0.25rem 0.25rem 0.7rem;
  overflow-wrap: anywhere;
  font-size: 0.8125rem;
  color: var(--f-ink);
  text-align: start;
  background: transparent;
  border: 0;
  border-radius: 0.625rem;
}

.svr__out {
  display: grid;
  flex: 0 0 auto;
  width: 2rem;
  height: 2rem;
  padding: 0;
  place-items: center;
  color: var(--f-ink-2);
  background: transparent;
  border: 0;
  border-radius: 0.625rem;
}

.svr__out:hover {
  color: var(--f-brick);
}

.svr__value p {
  flex: 1 1 100%;
  padding-top: 0.45rem;
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.3;
  color: var(--f-ink-2);
}

.svr__value p.is-unnamed {
  color: var(--f-amber);
}

.svr__actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.25rem 1rem;
}

.svr__link {
  display: inline-flex;
  gap: 0.25rem;
  align-items: center;
  min-height: 1.75rem;
  padding: 0;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-accent);
  background: none;
  border: 0;
}

.svr__link.is-out {
  color: var(--f-brick);
}

.svr__before {
  flex: 1 1 100%;
  overflow-wrap: anywhere;
  font-size: 0.75rem;
  color: var(--f-ink-2);
}

.svr__stepper {
  display: inline-flex;
  align-items: center;
  background: var(--f-field);
  border-radius: 0.625rem;
}

.svr__stepper button {
  display: grid;
  width: 2.25rem;
  height: 2rem;
  padding: 0;
  place-items: center;
  color: var(--f-ink);
  background: transparent;
  border: 0;
  border-radius: 0.625rem;
}

.svr__stepper button:disabled {
  opacity: 0.35;
}

.svr__stepper output {
  min-width: 1.75rem;
  font-size: 0.875rem;
  font-weight: 600;
  text-align: center;
}

.svr__foot {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  align-items: center;
  justify-content: space-between;
  padding: 0.625rem 0.875rem;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
}

.svr__foot .svr__clear {
  color: var(--f-brick);
  background: var(--f-brick-soft);
}

@container (max-width: 34rem) {
  .svr__row {
    grid-template-columns: minmax(0, 1fr);
  }

  .is-list .svr__label,
  .svr__value p {
    padding-top: 0;
  }

  .svr__stepper button {
    width: 2.75rem;
    height: 2.5rem;
  }

  .svr__name,
  .svr__out {
    min-height: 2.5rem;
  }

  .svr__out {
    width: 2.5rem;
  }

  .svr__link {
    min-height: 2.25rem;
  }
}
</style>
