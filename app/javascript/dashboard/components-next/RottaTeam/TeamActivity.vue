<script setup>
import { computed, onBeforeUnmount, onMounted, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import RottaTeamAPI from 'dashboard/api/rottaTeam';
import { isMaster, teamWindow } from 'dashboard/helper/rottaTeam';
import {
  ACTS,
  actText,
  clock,
  dayOf,
  dayText,
  moveDay,
  spent,
} from 'dashboard/helper/rottaTeamActivity';

// The day of one person: when they were here and what they did.
const REFRESH = 30000;
const router = useRouter();
const people = ref([]);
const chosen = ref(null);
const day = ref(dayOf());
const data = ref(null);
const state = ref('loading');
const onlyWarnings = ref(false);
let asked = 0;

const load = async () => {
  if (!chosen.value) return;
  asked += 1;
  const mine = asked;
  try {
    const answer = await RottaTeamAPI.activity(chosen.value, day.value);
    if (mine !== asked) return;
    data.value = answer.data;
    state.value = 'ready';
  } catch {
    if (mine === asked && state.value !== 'ready') state.value = 'failed';
  }
};
const start = async () => {
  state.value = 'loading';
  try {
    const answer = await RottaTeamAPI.show();
    people.value = answer.data.people.filter(({ role }) =>
      isMaster() ? ['manager', 'agent'].includes(role) : role === 'agent'
    );
    chosen.value = people.value[0]?.id || null;
    if (!chosen.value) state.value = 'empty';
  } catch {
    state.value = 'failed';
  }
};
watch([chosen, day], () => {
  state.value = 'loading';
  onlyWarnings.value = false;
  load();
});
let timer = 0;
onMounted(() => {
  start();
  timer = setInterval(
    () => !document.hidden && day.value === dayOf() && load(),
    REFRESH
  );
});
onBeforeUnmount(() => clearInterval(timer));

const acts = computed(() =>
  (data.value?.acts || []).filter(
    ({ kind }) => !onlyWarnings.value || kind === 'warning'
  )
);
const numbers = computed(() => {
  const { count = {}, seconds } = data.value || {};
  return [
    { name: 'No chat', value: spent(seconds) },
    { name: 'Mensagens', value: count.messages || 0 },
    { name: 'Clientes', value: count.customers || 0 },
    { name: 'Documentos', value: count.documents || 0 },
  ];
});
const open = act => {
  teamWindow.minimized = true;
  router.push({
    name: 'inbox_conversation',
    params: { conversation_id: act.conversation_id },
  });
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="tact">
    <p v-if="state === 'empty'" class="tact__state">
      Ainda não há atendentes. Quando alguém entrar, o dia de cada um aparece
      aqui.
    </p>
    <template v-else>
      <header>
        <div
          v-if="people.length"
          class="tact__people"
          role="radiogroup"
          aria-label="Pessoa"
        >
          <button
            v-for="person in people"
            :key="person.id"
            type="button"
            role="radio"
            :aria-checked="person.id === chosen"
            @click="chosen = person.id"
          >
            {{ person.name }}
          </button>
        </div>
        <div class="tact__day">
          <button
            type="button"
            aria-label="Dia anterior"
            @click="day = moveDay(day, -1)"
          >
            <Icon icon="i-lucide-chevron-left" />
          </button>
          <b aria-live="polite">{{ dayText(day) }}</b>
          <button
            type="button"
            aria-label="Próximo dia"
            :disabled="day >= dayOf()"
            @click="day = moveDay(day, 1)"
          >
            <Icon icon="i-lucide-chevron-right" />
          </button>
        </div>
      </header>
      <p v-if="state === 'loading'" class="tact__state" role="status">
        <Icon icon="i-lucide-loader-circle" class="animate-spin" /> Abrindo o
        dia…
      </p>
      <div v-else-if="state === 'failed'" class="tact__state" role="alert">
        A atividade não carregou.
        <button
          type="button"
          class="fin-btn"
          @click="people.length ? load() : start()"
        >
          Tentar de novo
        </button>
      </div>
      <template v-else>
        <dl>
          <div v-for="item in numbers" :key="item.name">
            <dt>{{ item.name }}</dt>
            <dd>{{ item.value }}</dd>
          </div>
        </dl>
        <p v-if="data.shifts.length" class="tact__shifts">
          Esteve no chat
          {{
            data.shifts
              .map(({ from, to }) => `das ${clock(from)} às ${clock(to)}`)
              .join(', ')
          }}
        </p>
        <button
          v-if="data.count.warnings"
          type="button"
          class="tact__warn"
          :aria-pressed="onlyWarnings"
          @click="onlyWarnings = !onlyWarnings"
        >
          <Icon icon="i-lucide-triangle-alert" />
          {{
            onlyWarnings
              ? 'Ver o dia inteiro'
              : `${data.count.warnings} para conferir`
          }}
        </button>
        <p v-if="!acts.length" class="tact__state">
          Nada registrado neste dia.
        </p>
        <ul v-else>
          <li
            v-for="act in acts"
            :key="act.id"
            :class="{ 'is-warning': act.kind === 'warning' }"
          >
            <Icon :icon="ACTS[act.kind] || ACTS.customer" class="tact__icon" />
            <span>
              <b>{{ actText(act) }}</b>
              <button
                v-if="act.conversation_id"
                type="button"
                @click="open(act)"
              >
                {{ act.customer || 'Abrir a conversa' }}
              </button>
            </span>
            <time :datetime="act.at">{{ clock(act.at) }}</time>
          </li>
        </ul>
      </template>
    </template>
  </div>
</template>

<style scoped>
.tact {
  padding: 0 0.375rem;
  font-size: 0.875rem;
  color: var(--f-ink-2);
}

.tact header {
  display: flex;
  flex-wrap: wrap;
  gap: 0.75rem;
  align-items: center;
  justify-content: space-between;
}

.tact p {
  margin: 0;
}

.tact .tact__state {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  align-items: center;
  padding: 3.5rem 1rem;
  text-align: center;
}

.tact__people {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
}

.tact__people button,
.tact__warn {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
  min-height: 2.25rem;
  padding: 0 0.875rem;
  font-size: 0.8125rem;
  font-weight: 600;
  color: var(--f-ink);
  background: var(--f-field);
  border: 0;
  border-radius: 999px;
}

.tact__people [aria-checked='true'] {
  color: #fff;
  background: var(--rotta-accent-bottom, #a45730);
}

.tact__day {
  display: flex;
  gap: 0.25rem;
  align-items: center;
}

.tact__day b {
  min-width: 6rem;
  font-weight: 650;
  color: var(--f-ink);
  text-align: center;
}

.tact__day button {
  display: grid;
  place-items: center;
  width: 2.25rem;
  height: 2.25rem;
  color: var(--f-ink);
  background: var(--f-field);
  border: 0;
  border-radius: 999px;
}

.tact__day button:disabled {
  opacity: 0.4;
}

.tact dl {
  display: grid;
  grid-template-columns: repeat(4, minmax(0, 1fr));
  margin: 1rem 0 0.75rem;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
}

.tact dl div {
  padding: 0.75rem 1rem;
}

.tact dt {
  font-size: 0.75rem;
}

.tact dd {
  margin: 0;
  font-size: 1.125rem;
  font-weight: 650;
  font-variant-numeric: tabular-nums;
  color: var(--f-ink);
}

.tact__shifts {
  font-size: 0.8125rem;
}

.tact__warn {
  margin-top: 0.75rem;
  background: var(--f-amber-soft);
}

.tact ul {
  padding: 0.25rem 1rem;
  margin: 0.75rem 0 0;
  list-style: none;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
}

.tact li {
  display: flex;
  gap: 0.75rem;
  align-items: flex-start;
  padding: 0.625rem 0;
  border-bottom: 0.5px solid var(--f-line);
}

.tact li:last-child {
  border-bottom: 0;
}

.tact .tact__icon {
  flex-shrink: 0;
  width: 1.125rem;
  height: 1.125rem;
  margin-top: 0.0625rem;
}

.tact .is-warning .tact__icon {
  color: var(--f-bad, #9a3f37);
}

.tact li > span:not(.tact__icon) {
  display: flex;
  flex: 1;
  flex-direction: column;
  align-items: flex-start;
  min-width: 0;
}

.tact li b {
  font-weight: 550;
  color: var(--f-ink);
  overflow-wrap: anywhere;
}

.tact li button {
  padding: 0.125rem 0;
  font-size: 0.8125rem;
  color: var(--f-ink-2);
  text-align: start;
  text-decoration: underline;
  text-underline-offset: 0.1875rem;
  background: transparent;
  border: 0;
}

.tact time {
  font-size: 0.8125rem;
  font-variant-numeric: tabular-nums;
}

@media (max-width: 560px) {
  .tact dl {
    grid-template-columns: repeat(2, minmax(0, 1fr));
  }
}
</style>
