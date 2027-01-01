<script setup>
import { computed, onMounted, reactive, ref, watch } from 'vue';
import { useRouter } from 'vue-router';
import { useAlert } from 'dashboard/composables';
import { useAccount } from 'dashboard/composables/useAccount';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ReportFiles from '../RottaReport/ReportFiles.vue';
import RottaReportsAPI from 'dashboard/api/rottaReports';
import { kindOf, statusOf } from 'dashboard/helper/rottaReport';
import { GROUPS, teamWindow } from 'dashboard/helper/rottaTeam';

// What the team reported, for the master: new ones first, where it happened and
// the answer, which goes to who wrote it.
const ENDS = [
  { key: 'fixed', name: 'Corrigido' },
  { key: 'guided', name: 'Expliquei como fazer' },
  { key: 'later', name: 'Fica para depois' },
  { key: 'closed', name: 'Encerrar' },
];
const router = useRouter();
const { accountId } = useAccount();
const reports = ref([]);
const loading = ref(true);
const failed = ref(false);
const group = ref('new');
const answering = reactive({ id: '', text: '', status: 'fixed' });
const saving = ref('');
let picked = false;

const count = key => {
  const { has } = GROUPS.find(item => item.key === key);
  return reports.value.filter(({ status }) => has(status)).length;
};
const shown = computed(() => {
  const { has } = GROUPS.find(({ key }) => key === group.value);
  return reports.value.filter(({ status }) => has(status));
});
const load = async () => {
  loading.value = true;
  failed.value = false;
  try {
    const { data } = await RottaReportsAPI.list(true);
    reports.value = data.reports;
    teamWindow.waiting = count('new');
    // Opens where there is something to see.
    if (!picked) group.value = ['new', 'open', 'done'].find(count) || 'all';
  } catch {
    failed.value = true;
  } finally {
    loading.value = false;
  }
};
const pick = key => {
  picked = true;
  group.value = key;
};
onMounted(load);
watch(() => teamWindow.arrived, load);

const save = async (report, changes) => {
  if (saving.value) return false;
  saving.value = report.id;
  try {
    const { data } = await RottaReportsAPI.answer(report.id, changes);
    Object.assign(report, data.report);
    teamWindow.waiting = count('new');
    return true;
  } catch (error) {
    useAlert(
      error.response?.data?.error || 'Não salvou. Nada mudou. Tente de novo.'
    );
    return false;
  } finally {
    saving.value = '';
  }
};
const look = async report => {
  if (await save(report, { status: 'looking' }))
    useAlert(`Relato nº ${report.number} em análise.`);
};
const startAnswer = report => {
  Object.assign(answering, {
    id: report.id,
    text: report.answer || '',
    status: ENDS.some(({ key }) => key === report.status)
      ? report.status
      : 'fixed',
  });
};
const sendAnswer = async report => {
  const text = answering.text.trim();
  if (!text) return;
  const { status } = answering;
  if (!(await save(report, { status, answer: text }))) return;
  answering.id = '';
  useAlert(`Resposta enviada para ${report.user_name}.`);
};

const openConversation = id => {
  teamWindow.minimized = true;
  router.push(`/app/accounts/${accountId.value}/conversations/${id}`);
};
const moment = value =>
  new Intl.DateTimeFormat('pt-BR', {
    day: '2-digit',
    month: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
    timeZone: 'America/Sao_Paulo',
  }).format(new Date(value));
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <section class="trep" aria-label="Relatos da equipe">
    <div class="trep__groups" role="group" aria-label="Situação">
      <button
        v-for="item in GROUPS"
        :key="item.key"
        type="button"
        class="fin-btn"
        :class="{ 'is-soft': group === item.key }"
        :aria-pressed="group === item.key"
        @click="pick(item.key)"
      >
        {{ item.name }} <small>{{ count(item.key) }}</small>
      </button>
    </div>

    <p v-if="loading && !reports.length" class="trep__state" role="status">
      <Icon icon="i-lucide-loader-circle" class="animate-spin" /> Carregando…
    </p>
    <div v-else-if="failed" class="trep__state" role="alert">
      Os relatos não carregaram.
      <button type="button" class="fin-btn" @click="load">
        Tentar de novo
      </button>
    </div>
    <div v-else-if="!shown.length" class="trep__state">
      <Icon icon="i-lucide-inbox" />
      <b>Nenhum relato aqui</b>
      <span>Quando alguém relatar, você é avisado na hora.</span>
    </div>

    <ol v-else>
      <li v-for="report in shown" :key="report.id">
        <header>
          <Icon :icon="kindOf(report.kind).icon" />
          <b>{{ report.user_name }}</b>
          <small>
            Nº {{ report.number }}, {{ moment(report.created_at) }}
          </small>
          <span
            class="trep__pill"
            :class="`is-${statusOf(report.status).tone}`"
          >
            <Icon :icon="statusOf(report.status).icon" />
            {{ statusOf(report.status).name }}
          </span>
        </header>
        <p class="trep__kind">{{ kindOf(report.kind).name }}</p>
        <p class="trep__text">{{ report.message }}</p>
        <ReportFiles v-if="report.files?.length" :files="report.files" />
        <div v-if="report.verdict" class="trep__note">
          <b>O que foi encontrado</b>
          <p>{{ report.verdict }}</p>
        </div>
        <div
          v-if="report.answer && answering.id !== report.id"
          class="trep__answer"
        >
          <b>Sua resposta</b>
          <p>{{ report.answer }}</p>
        </div>

        <form
          v-if="answering.id === report.id"
          class="trep__form"
          @submit.prevent="sendAnswer(report)"
        >
          <label :for="`trep-${report.id}`">
            Resposta para {{ report.user_name }}
          </label>
          <textarea
            :id="`trep-${report.id}`"
            v-model="answering.text"
            rows="4"
            placeholder="Escreva em palavras simples o que mudou ou como fazer"
          />
          <div class="trep__ends" role="group" aria-label="Como fica o relato">
            <button
              v-for="end in ENDS"
              :key="end.key"
              type="button"
              class="fin-btn"
              :class="{ 'is-soft': answering.status === end.key }"
              :aria-pressed="answering.status === end.key"
              @click="answering.status = end.key"
            >
              {{ end.name }}
            </button>
          </div>
          <div class="trep__actions">
            <button
              type="submit"
              class="fin-btn is-main"
              :disabled="!answering.text.trim() || saving === report.id"
            >
              Enviar resposta
            </button>
            <button type="button" class="fin-btn" @click="answering.id = ''">
              Voltar
            </button>
          </div>
        </form>
        <div v-else class="trep__actions">
          <button
            type="button"
            class="fin-btn is-soft"
            :disabled="saving === report.id"
            @click="startAnswer(report)"
          >
            <Icon icon="i-lucide-message-circle" />
            {{ report.answer ? 'Mudar a resposta' : 'Responder' }}
          </button>
          <button
            v-if="report.status === 'new'"
            type="button"
            class="fin-btn"
            :disabled="saving === report.id"
            @click="look(report)"
          >
            <Icon icon="i-lucide-search" /> Estou vendo
          </button>
          <button
            v-if="report.context?.conversation_id"
            type="button"
            class="fin-btn"
            @click="openConversation(report.context.conversation_id)"
          >
            <Icon icon="i-lucide-arrow-up-right" /> Abrir a conversa
          </button>
        </div>
      </li>
    </ol>
  </section>
</template>

<style scoped>
.trep {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
  padding: 0 0.375rem;
  font-size: 0.875rem;
  color: var(--f-ink-2);
}

.trep p {
  margin: 0;
}

.trep b {
  font-weight: 600;
  color: var(--f-ink);
}

.trep__groups,
.trep__ends,
.trep__actions {
  display: flex;
  flex-wrap: wrap;
  gap: 0.5rem;
}

.trep__groups small {
  font-size: 0.75rem;
  font-variant-numeric: tabular-nums;
  opacity: 0.75;
}

.trep__state {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  align-items: center;
  padding: 3.5rem 1rem;
  text-align: center;
}

.trep__state > :first-child:not(button) {
  width: 1.75rem;
  height: 1.75rem;
  color: var(--f-ink-3);
}

.trep ol {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  padding: 0;
  margin: 0;
  list-style: none;
}

.trep ol > li {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  padding: 1rem;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
}

.trep header {
  display: flex;
  flex-wrap: wrap;
  gap: 0.25rem 0.5rem;
  align-items: center;
}

.trep header > :first-child {
  width: 1.0625rem;
  height: 1.0625rem;
  color: var(--f-accent);
}

.trep header small {
  flex: 1;
  font-size: 0.75rem;
  white-space: nowrap;
}

.trep__pill {
  display: inline-flex;
  gap: 0.25rem;
  align-items: center;
  padding: 0.125rem 0.5rem;
  font-size: 0.75rem;
  font-weight: 600;
  white-space: nowrap;
  background: var(--f-field);
  border-radius: 999px;
}

.trep__pill.is-amber {
  color: color-mix(in srgb, var(--f-amber), var(--f-ink) 15%);
  background: var(--f-amber-soft);
}

.trep__pill.is-green {
  color: color-mix(in srgb, var(--f-sage), var(--f-ink) 25%);
  background: var(--f-sage-soft);
}

.trep__kind {
  font-size: 0.75rem;
}

.trep__text,
.trep__note p,
.trep__answer p {
  line-height: 1.5;
  color: var(--f-ink);
  overflow-wrap: anywhere;
  white-space: pre-wrap;
}

.trep__note,
.trep__answer {
  display: flex;
  flex-direction: column;
  gap: 0.125rem;
  padding: 0.75rem 0.875rem;
  background: var(--f-field);
  border-radius: 0.75rem;
}

.trep__answer {
  background: var(--f-sage-soft);
}

.trep__form {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
}

.trep__form label {
  font-weight: 600;
  color: var(--f-ink);
}

.trep__form textarea {
  width: 100%;
  min-height: 6rem;
  padding: 0.625rem 0.75rem;
  margin: 0;
  font-size: 0.875rem;
  line-height: 1.5;
  color: var(--f-ink);
  resize: vertical;
  background: var(--f-field);
  border: 0;
  border-radius: 0.75rem;
}

.trep__form textarea:focus-visible {
  outline: 2px solid var(--f-accent);
  outline-offset: 1px;
}

@media (max-width: 767px) {
  /* Below 16px the iPhone zooms the page in when the field is touched. */
  .trep__form textarea {
    font-size: 1rem;
  }
}

@media (pointer: coarse) {
  .trep .fin-btn.fin-btn {
    min-height: 2.75rem;
  }
}
</style>
