<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<script setup>
/* eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text */
import { computed, onMounted, ref } from 'vue';
import {
  formatBRL,
  parseMoney,
  splitTotal,
} from 'dashboard/helper/rottaPayments';

// Another total for the move, showing before saving where the difference goes.
const props = defineProps({
  view: { type: Object, required: true },
  amount: { type: Number, required: true },
  busy: { type: String, default: '' },
});
const emit = defineEmits(['save', 'cancel']);

const text = ref(formatBRL(props.amount));
const reason = ref('');
const input = ref(null);
onMounted(() => input.value?.select());

const total = computed(() => parseMoney(text.value));
const split = computed(() => {
  if (total.value === null)
    return { problem: 'Escreva o valor, por exemplo 4.400,00.' };
  return splitTotal(props.view, total.value);
});
const isSame = computed(() => split.value.difference === 0);
const canSave = computed(
  () => !props.busy && !split.value.problem && !isSame.value
);
const difference = computed(() => {
  if (split.value.problem || isSame.value) return '';
  const value = formatBRL(Math.abs(split.value.difference));
  return split.value.difference > 0 ? `${value} a mais` : `${value} a menos`;
});
const isSaving = computed(() => props.busy.startsWith('total'));

const submit = () => {
  if (!canSave.value) return;
  emit('save', {
    total: total.value,
    from: props.view.total,
    amounts: split.value.amounts,
    reason: reason.value.trim(),
  });
};
</script>

<template>
  <form
    class="fin-card fin-total"
    aria-label="Alterar o valor total"
    @submit.prevent="submit"
    @keydown.esc.stop="emit('cancel')"
  >
    <div class="fin-total__fields">
      <label>
        Novo valor total
        <input
          ref="input"
          v-model="text"
          class="fin-input"
          type="text"
          inputmode="decimal"
          autocomplete="off"
        />
      </label>
      <label>
        Motivo (opcional)
        <input
          v-model="reason"
          class="fin-input"
          type="text"
          maxlength="120"
          placeholder="Ex.: incluiu uma geladeira"
        />
      </label>
    </div>

    <p v-if="split.problem" class="fin-total__problem" role="alert">
      {{ split.problem }}
    </p>
    <template v-else>
      <p class="fin-total__lead" aria-live="polite">
        <template v-if="difference">
          <strong>{{ difference }}</strong>
          {{
            view.received
              ? 'só nas parcelas que ainda faltam. O que já foi pago não muda.'
              : 'divididos entre as parcelas.'
          }}
        </template>
        <template v-else>Escreva o novo valor para ver a divisão.</template>
      </p>
      <ul class="fin-total__parts">
        <li
          v-for="stage in view.stages"
          :key="stage.key"
          :class="{ 'is-paid': stage.paid }"
        >
          <span>
            <span
              class="size-3.5"
              :class="stage.paid ? 'i-lucide-check' : stage.icon"
              aria-hidden="true"
            />
            {{ stage.name }}
          </span>
          <span v-if="stage.paid || split.amounts[stage.key] === stage.due">
            {{ formatBRL(stage.due) }}{{ stage.paid ? ', já pago' : '' }}
          </span>
          <span v-else>
            <s>{{ formatBRL(stage.due) }}</s>
            <span
              class="i-lucide-arrow-right size-3.5"
              aria-label="passa para"
            />
            <strong>{{ formatBRL(split.amounts[stage.key]) }}</strong>
          </span>
        </li>
      </ul>
    </template>

    <div class="fin-total__end">
      <p>Muda aqui e no hub. O contrato já assinado continua como está.</p>
      <div>
        <button type="button" class="fin-btn is-plain" @click="emit('cancel')">
          Cancelar
        </button>
        <button type="submit" class="fin-btn is-main" :disabled="!canSave">
          <span
            v-if="isSaving"
            class="i-lucide-loader-circle size-3.5 motion-safe:animate-spin"
            aria-hidden="true"
          />
          {{ isSaving ? 'Salvando' : 'Salvar novo total' }}
        </button>
      </div>
    </div>
  </form>
</template>

<style scoped>
.fin-total {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
}

.fin-total__fields {
  display: grid;
  grid-template-columns: minmax(0, 11rem) minmax(0, 1fr);
  gap: 0.625rem;
}

.fin-total__fields label {
  display: flex;
  flex-direction: column;
  gap: 0.25rem;
  margin: 0;
  font-size: 0.75rem;
  font-weight: 600;
  color: var(--f-ink-2);
}

.fin-total p {
  margin: 0;
  font-size: 0.8125rem;
  line-height: 1.4;
  color: var(--f-ink-2);
}

.fin-total__lead strong {
  color: var(--f-ink);
}

.fin-total .fin-total__problem {
  font-weight: 600;
  color: var(--f-brick);
}

.fin-total__parts {
  padding: 0;
  margin: 0;
  list-style: none;
}

.fin-total__parts li {
  display: flex;
  gap: 0.75rem;
  align-items: center;
  justify-content: space-between;
  min-height: 2rem;
  font-size: 0.8125rem;
}

.fin-total__parts li + li {
  border-top: 1px solid var(--f-line);
}

.fin-total__parts li > span {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
}

.fin-total__parts .is-paid {
  color: var(--f-sage);
}

.fin-total__parts s {
  color: var(--f-ink-3);
}

.fin-total__end {
  display: flex;
  flex-wrap: wrap;
  gap: 0.625rem;
  align-items: center;
  justify-content: space-between;
}

.fin-total__end p {
  flex: 1 1 14rem;
  font-size: 0.75rem;
}

.fin-total__end > div {
  display: flex;
  gap: 0.375rem;
  margin-inline-start: auto;
}

@container (max-width: 34rem) {
  .fin-total__fields {
    grid-template-columns: minmax(0, 1fr);
  }
}
</style>
