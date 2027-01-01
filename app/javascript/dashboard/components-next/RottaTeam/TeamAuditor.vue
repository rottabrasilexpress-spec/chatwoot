<script setup>
import { computed, onMounted, reactive, ref } from 'vue';
import { useRouter } from 'vue-router';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import RottaTeamAPI from 'dashboard/api/rottaTeam';
import { isMaster, teamWindow } from 'dashboard/helper/rottaTeam';
import {
  FINDINGS,
  WEIGHTS,
  clock,
  dayOf,
  dayText,
} from 'dashboard/helper/rottaTeamActivity';

// What the AI noticed in what the team wrote. The master says when it is wrong,
// and the next readings follow that.
const router = useRouter();
const findings = ref([]);
const state = ref('loading');
const filter = ref('problems');
const busy = ref(0);
const failure = ref('');
const disagreeing = reactive({ id: 0, comment: '' });

const load = async () => {
  state.value = 'loading';
  try {
    findings.value = (await RottaTeamAPI.findings()).data.findings;
    state.value = 'ready';
  } catch {
    state.value = 'failed';
  }
};
onMounted(load);

const FILTERS = [
  {
    key: 'problems',
    name: 'Para melhorar',
    has: item => item.kind !== 'praise',
  },
  { key: 'praise', name: 'Mandou bem', has: item => item.kind === 'praise' },
];
const live = computed(() =>
  findings.value.filter(({ verdict }) => verdict !== 'wrong')
);
const shown = computed(() =>
  live.value.filter(FILTERS.find(({ key }) => key === filter.value).has)
);
const judge = async (item, verdict, comment = '') => {
  if (busy.value) return;
  busy.value = item.id;
  failure.value = '';
  try {
    findings.value = (
      await RottaTeamAPI.judge(item.id, { verdict, comment })
    ).data.findings;
    Object.assign(disagreeing, { id: 0, comment: '' });
  } catch {
    failure.value = 'Não deu para guardar. Tente de novo.';
  } finally {
    busy.value = 0;
  }
};
const open = item => {
  teamWindow.minimized = true;
  router.push({
    name: 'inbox_conversation',
    params: { conversation_id: item.conversation_id },
    query: { messageId: item.message_id },
  });
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <div class="taud">
    <p v-if="state === 'loading'" class="taud__state" role="status">
      <Icon icon="i-lucide-loader-circle" class="animate-spin" /> Abrindo…
    </p>
    <div v-else-if="state === 'failed'" class="taud__state" role="alert">
      Os apontamentos não carregaram.
      <button type="button" class="fin-btn" @click="load">
        Tentar de novo
      </button>
    </div>
    <template v-else>
      <p class="taud__intro">
        A IA lê de hora em hora o que a equipe escreveu aos clientes. Ela pode
        errar: confira a conversa antes de falar com a pessoa.
      </p>
      <div class="taud__filters" role="radiogroup" aria-label="Mostrar">
        <button
          v-for="item in FILTERS"
          :key="item.key"
          type="button"
          role="radio"
          :aria-checked="filter === item.key"
          @click="filter = item.key"
        >
          {{ item.name }} <small>{{ live.filter(item.has).length }}</small>
        </button>
      </div>
      <p v-if="failure" role="alert" class="taud__error">{{ failure }}</p>
      <p v-if="!shown.length" class="taud__state">
        {{
          filter === 'praise'
            ? 'Nenhum destaque nos últimos 30 dias.'
            : 'Nada para melhorar nos últimos 30 dias.'
        }}
      </p>
      <article v-for="item in shown" :key="item.id">
        <header>
          <Icon :icon="FINDINGS[item.kind].icon" class="taud__icon" />
          <b>{{ FINDINGS[item.kind].name }}</b>
          <em v-if="item.kind !== 'praise'" :class="`is-${item.weight}`">
            {{ WEIGHTS[item.weight] }}
          </em>
        </header>
        <p>{{ item.summary }}</p>
        <blockquote>{{ item.excerpt }}</blockquote>
        <p v-if="item.reason">{{ item.reason }}</p>
        <p v-if="item.suggestion" class="taud__better">
          <b>Podia ser assim:</b> {{ item.suggestion }}
        </p>
        <footer>
          <small>
            {{ item.person.name }} com {{ item.customer }},
            {{ dayText(dayOf(new Date(item.at))).toLowerCase() }} às
            {{ clock(item.at) }}
          </small>
          <div>
            <button type="button" class="fin-btn" @click="open(item)">
              Ver a conversa
            </button>
            <template v-if="isMaster() && disagreeing.id !== item.id">
              <span v-if="item.verdict === 'right'" class="taud__agreed">
                <Icon icon="i-lucide-check" /> Você concordou
              </span>
              <template v-else>
                <button
                  type="button"
                  class="fin-btn"
                  :disabled="!!busy"
                  @click="
                    Object.assign(disagreeing, { id: item.id, comment: '' })
                  "
                >
                  Não concordo
                </button>
                <button
                  type="button"
                  class="fin-btn"
                  :disabled="!!busy"
                  @click="judge(item, 'right')"
                >
                  Concordo
                </button>
              </template>
            </template>
          </div>
        </footer>
        <form
          v-if="disagreeing.id === item.id"
          @submit.prevent="judge(item, 'wrong', disagreeing.comment)"
        >
          <label>
            Por que não é um problema? A IA aprende com isso.
            <input v-model="disagreeing.comment" type="text" maxlength="250" />
          </label>
          <div>
            <button type="button" class="fin-btn" @click="disagreeing.id = 0">
              Voltar
            </button>
            <button type="submit" class="fin-btn is-main" :disabled="!!busy">
              Tirar da lista
            </button>
          </div>
        </form>
      </article>
    </template>
  </div>
</template>

<style scoped>
.taud {
  padding: 0 0.375rem;
  font-size: 0.875rem;
  line-height: 1.5;
  color: var(--f-ink-2);
}

.taud p {
  margin: 0;
}

.taud .taud__state {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  align-items: center;
  padding: 3.5rem 1rem;
  text-align: center;
}

.taud .taud__error {
  margin-top: 0.75rem;
  color: var(--f-bad, #9a3f37);
}

.taud__filters {
  display: flex;
  flex-wrap: wrap;
  gap: 0.375rem;
  margin: 0.75rem 0;
}

.taud__filters button {
  min-height: 2.25rem;
  padding: 0 0.875rem;
  font-size: 0.8125rem;
  font-weight: 600;
  color: var(--f-ink);
  background: var(--f-field);
  border: 0;
  border-radius: 999px;
}

.taud__filters [aria-checked='true'] {
  color: #fff;
  background: var(--rotta-accent-bottom, #a45730);
}

.taud article {
  display: flex;
  flex-direction: column;
  gap: 0.5rem;
  padding: 1rem;
  margin-top: 0.625rem;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
}

.taud header,
.taud footer,
.taud footer > div,
.taud form > div {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
  align-items: center;
}

.taud header b,
.taud article > p:first-of-type {
  color: var(--f-ink);
}

.taud .taud__icon {
  width: 1.125rem;
  height: 1.125rem;
}

.taud em {
  padding: 0.125rem 0.5rem;
  font-size: 0.75rem;
  font-style: normal;
  font-weight: 600;
  background: var(--f-field);
  border-radius: 999px;
}

.taud em.is-high {
  color: #fff;
  background: var(--f-bad, #9a3f37);
}

.taud em.is-medium {
  color: var(--f-ink);
  background: var(--f-amber-soft);
}

.taud blockquote {
  padding: 0.625rem 0.75rem;
  margin: 0;
  color: var(--f-ink);
  overflow-wrap: anywhere;
  background: var(--f-field);
  border-radius: 0.75rem;
}

.taud footer {
  justify-content: space-between;
}

.taud__agreed {
  display: inline-flex;
  gap: 0.25rem;
  align-items: center;
  font-size: 0.8125rem;
  color: var(--f-sage);
}

.taud form {
  padding: 0.75rem;
  background: var(--f-field);
  border-radius: 0.875rem;
}

.taud label {
  display: block;
  margin: 0 0 0.625rem;
  font-size: 0.8125rem;
  color: var(--f-ink);
}

.taud input {
  display: block;
  width: 100%;
  height: 2.5rem !important;
  padding: 0 0.75rem;
  margin: 0.375rem 0 0 !important;
  font-size: 1rem;
  color: var(--f-ink);
  background: var(--f-card);
  border: 0;
  border-radius: 0.625rem;
}

.taud form > div {
  justify-content: flex-end;
}
</style>
