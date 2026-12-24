<script setup>
import { onMounted, ref } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import ReportFiles from './ReportFiles.vue';
import RottaReportsAPI from 'dashboard/api/rottaReports';
import {
  kindOf,
  openReport,
  reportWindow,
  statusOf,
} from 'dashboard/helper/rottaReport';

// What was already reported, how it is going and the answer.
const reports = ref([]);
const loading = ref(true);
const failed = ref(false);
const canSeeAll = ref(false);
const everyone = ref(false);
const opened = ref({});
const LONG = 260;

const load = async () => {
  loading.value = true;
  failed.value = false;
  try {
    const { data } = await RottaReportsAPI.list(everyone.value);
    reports.value = data.reports;
    canSeeAll.value = data.can_see_all;
    if (reportWindow.unseen) {
      await RottaReportsAPI.seen();
      reportWindow.unseen = 0;
    }
  } catch {
    failed.value = true;
  } finally {
    loading.value = false;
  }
};
const choose = value => {
  everyone.value = value;
  load();
};
onMounted(load);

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
  <section class="rep-list" aria-label="Relatos enviados">
    <div v-if="canSeeAll" class="rep-list__who" role="group">
      <button
        type="button"
        class="fin-btn"
        :class="{ 'is-soft': !everyone }"
        :aria-pressed="!everyone"
        @click="choose(false)"
      >
        Os meus
      </button>
      <button
        type="button"
        class="fin-btn"
        :class="{ 'is-soft': everyone }"
        :aria-pressed="everyone"
        @click="choose(true)"
      >
        De toda a equipe
      </button>
    </div>

    <p v-if="loading && !reports.length" class="rep-list__state">
      <Icon icon="i-lucide-loader-circle" class="animate-spin" /> Carregando…
    </p>
    <p v-else-if="failed" class="rep-list__state">
      Os relatos não carregaram.
      <button type="button" class="fin-btn" @click="load">
        Tentar de novo
      </button>
    </p>
    <div v-else-if="!reports.length" class="rep-list__state">
      <Icon icon="i-lucide-inbox" />
      <b>Nenhum relato ainda</b>
      <button type="button" class="fin-btn is-soft" @click="openReport('new')">
        Fazer um relato
      </button>
    </div>

    <ol v-else :class="{ 'is-loading': loading }">
      <li v-for="report in reports" :key="report.id">
        <header>
          <Icon :icon="kindOf(report.kind).icon" />
          <b>Nº {{ report.number }}</b>
          <small>
            <template v-if="everyone">{{ report.user_name }}, </template>
            {{ moment(report.created_at) }}
          </small>
          <span class="rep-pill" :class="`is-${statusOf(report.status).tone}`">
            <Icon :icon="statusOf(report.status).icon" />
            {{ statusOf(report.status).name }}
          </span>
        </header>
        <p
          class="rep-list__text"
          :class="{
            'is-short': report.message.length > LONG && !opened[report.id],
          }"
        >
          {{ report.message }}
        </p>
        <button
          v-if="report.message.length > LONG"
          type="button"
          class="rep-list__more"
          @click="opened[report.id] = !opened[report.id]"
        >
          {{ opened[report.id] ? 'Mostrar menos' : 'Ler tudo' }}
        </button>
        <ReportFiles v-if="report.files.length" :files="report.files" />
        <div v-if="report.answer" class="rep-list__answer">
          <b>Resposta</b>
          <p>{{ report.answer }}</p>
        </div>
      </li>
    </ol>
  </section>
</template>

<style scoped>
.rep-list {
  display: flex;
  flex-direction: column;
  gap: 0.875rem;
  font-size: 0.875rem;
  color: var(--f-ink-2);
}

.rep-list__who {
  display: flex;
  gap: 0.5rem;
}

.rep-list__state {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  align-items: center;
  padding: 3rem 1rem;
  margin: 0;
  text-align: center;
}

.rep-list__state > :first-child:not(button) {
  width: 1.75rem;
  height: 1.75rem;
  color: var(--f-ink-3);
}

.rep-list b {
  font-weight: 600;
  color: var(--f-ink);
}

.rep-list ol {
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
  padding: 0;
  margin: 0;
  list-style: none;
  transition: opacity 150ms ease;
}

.rep-list ol.is-loading {
  opacity: 0.5;
}

.rep-list li {
  display: flex;
  flex-direction: column;
  gap: 0.625rem;
  padding: 0.875rem;
  background: var(--f-card);
  border-radius: 1rem;
  box-shadow: inset 0 0 0 0.5px var(--f-line);
}

/* ReportFiles is a list too. */
.rep-list :deep(.rep-files) li {
  display: block;
  padding: 0;
  background: transparent;
  box-shadow: none;
}

.rep-list header {
  display: flex;
  flex-wrap: wrap;
  gap: 0.25rem 0.5rem;
  align-items: center;
}

.rep-list header > :first-child {
  width: 1.0625rem;
  height: 1.0625rem;
  color: var(--f-accent);
}

.rep-list small {
  flex: 1;
  font-size: 0.75rem;
  white-space: nowrap;
}

.rep-pill {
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

.rep-pill.is-amber {
  color: color-mix(in srgb, var(--f-amber), var(--f-ink) 15%);
  background: var(--f-amber-soft);
}

.rep-pill.is-green {
  color: color-mix(in srgb, var(--f-sage), var(--f-ink) 25%);
  background: var(--f-sage-soft);
}

.rep-list__text {
  margin: 0;
  line-height: 1.5;
  color: var(--f-ink);
  overflow-wrap: anywhere;
  white-space: pre-wrap;
}

.rep-list__text.is-short {
  display: -webkit-box;
  overflow: hidden;
  -webkit-line-clamp: 4;
  -webkit-box-orient: vertical;
}

.rep-list__more {
  align-self: flex-start;
  padding: 0;
  font-size: 0.8125rem;
  font-weight: 600;
  color: var(--f-accent);
  background: transparent;
  border: 0;
}

.rep-list__answer {
  padding: 0.75rem 0.875rem;
  line-height: 1.5;
  background: var(--f-sage-soft);
  border-radius: 0.75rem;
}

.rep-list__answer p {
  margin: 0.125rem 0 0;
  color: var(--f-ink);
  overflow-wrap: anywhere;
  white-space: pre-wrap;
}

@media (pointer: coarse) {
  .rep-list__more {
    min-height: 2.25rem;
  }
}
</style>
