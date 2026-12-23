<script setup>
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { useCalendarActions } from './actions';
import {
  KINDS,
  dateRange,
  evidence,
  relativeDay,
} from 'dashboard/helper/rottaCalendar';

// A day the AI read in the conversation but will not change by itself: the
// client asked for it, nobody answered yet, or it was not clear.
const props = defineProps({
  move: { type: Object, required: true },
  request: { type: Object, required: true },
});

const { today, answer, isBusy } = useCalendarActions();
const busy = computed(() =>
  isBusy(`request-${props.move.id}-${props.request.kind}`)
);
const kind = computed(() => KINDS[props.request.kind].name.toLowerCase());
const day = computed(() =>
  dateRange(props.request.date, props.request.until, today.value)
);
const unclear = computed(() => props.request.reason === 'qual');
const happened = computed(() => props.request.reason === 'feita');
// "Hoje" and "ontem" are easier to answer than a date.
const when = computed(() => {
  const near = relativeDay(props.request.date, today.value);
  return ['hoje', 'ontem'].includes(near) ? near : `em ${day.value}`;
});
const title = computed(() => {
  const first = props.move.name.split(' ')[0];
  switch (props.request.reason) {
    case 'pedido':
      return `${first} pediu a ${kind.value} para ${day.value}`;
    case 'proposta':
      return `A equipe ofereceu ${kind.value} para ${day.value}`;
    case 'intervalo':
      return `A ${kind.value} ficou entre ${day.value}`;
    case 'qual':
      return `Combinaram ${day.value}. É a coleta ou a entrega?`;
    case 'feita':
      return `A ${kind.value} já foi feita ${when.value}?`;
    default:
      return `A ${kind.value} mudou para ${day.value}?`;
  }
});
const hint = computed(() => {
  const { move, request } = props;
  if (request.reason === 'proposta') return 'O cliente ainda não respondeu.';
  if (request.reason === 'longe')
    return 'É bem longe da data de agora, por isso a IA não mudou sozinha.';
  if (!happened.value) return `${evidence(request)}. Espera a sua confirmação.`;
  const shown =
    request.kind === 'delivery'
      ? dateRange(move.delivery_on, null, today.value)
      : dateRange(move.starts_on, move.ends_on, today.value);
  return `${evidence(request)}. No calendário está ${shown}.`;
});
const accept = computed(() =>
  happened.value
    ? `Sim, foi ${KINDS[props.request.kind].done.toLowerCase()}`
    : `Mudar a ${kind.value}`
);
const yes = as => answer(props.move, props.request, true, as);
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <section class="cal-ask" aria-label="Data para conferir">
    <Icon icon="i-lucide-sparkles" class="cal-ask__icon" />
    <div>
      <h3>{{ title }}</h3>
      <q v-if="request.quote">{{ request.quote }}</q>
      <p>{{ hint }}</p>
      <div class="cal-ask__buttons">
        <template v-if="unclear">
          <button
            v-for="(item, key) in KINDS"
            :key="key"
            type="button"
            class="fin-btn is-main"
            :disabled="busy"
            @click="yes(key)"
          >
            É a {{ item.name.toLowerCase() }}
          </button>
        </template>
        <button
          v-else
          type="button"
          class="fin-btn is-main"
          :disabled="busy"
          @click="yes()"
        >
          {{ busy ? 'Salvando…' : accept }}
        </button>
        <button
          type="button"
          class="fin-btn"
          :disabled="busy"
          @click="answer(move, request, false)"
        >
          {{ happened ? 'Ainda não' : 'Deixar como está' }}
        </button>
      </div>
    </div>
  </section>
</template>

<style scoped>
.cal-ask {
  display: flex;
  gap: 0.625rem;
  padding: 0.8125rem 0.875rem;
  background: var(--f-amber-soft);
  border-radius: 1rem;
}

.cal-ask__icon {
  flex-shrink: 0;
  width: 1.125rem;
  height: 1.125rem;
  margin-top: 0.0625rem;
  color: var(--f-amber);
}

.cal-ask h3 {
  margin: 0;
  font-size: var(--t-md);
  font-weight: 650;
  line-height: 1.35;
}

.cal-ask q {
  display: block;
  margin-top: 0.1875rem;
  font-size: var(--t-sm);
  line-height: 1.4;
}

.cal-ask p {
  margin: 0.1875rem 0 0;
  font-size: var(--t-xs);
  color: var(--f-ink-2);
}

.cal-ask__buttons {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
  margin: 0.625rem 0 0 -1.75rem;
}
</style>
