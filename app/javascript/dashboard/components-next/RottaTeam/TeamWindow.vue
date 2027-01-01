<script setup>
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import RottaWindow from '../RottaWindow/RottaWindow.vue';
import TeamActivity from './TeamActivity.vue';
import TeamAnnouncements from './TeamAnnouncements.vue';
import TeamAuditor from './TeamAuditor.vue';
import TeamPeople from './TeamPeople.vue';
import TeamReports from './TeamReports.vue';
import { closeTeam, isMaster, teamWindow } from 'dashboard/helper/rottaTeam';

// "Equipe": who works here and, for the master, what the team reported.
const tabs = computed(() =>
  [
    { key: 'people', name: 'Pessoas' },
    { key: 'activity', name: 'Atividade' },
    { key: 'auditor', name: 'Auditora' },
    { key: 'announcements', name: 'Comunicados' },
    isMaster() && { key: 'reports', name: 'Relatos' },
  ].filter(Boolean)
);
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <RottaWindow
    v-model:minimized="teamWindow.minimized"
    label="Equipe"
    pill="Equipe"
    :width="820"
    :height="680"
    :min-width="360"
    :min-height="440"
    :pill-slot="3"
    storage-key="rotta_team_window"
    @close="closeTeam"
  >
    <template #center>
      <div
        v-if="tabs.length > 1"
        class="team-tabs"
        role="tablist"
        aria-label="Equipe"
      >
        <button
          v-for="tab in tabs"
          :key="tab.key"
          type="button"
          role="tab"
          :aria-selected="teamWindow.tab === tab.key"
          :class="{ 'is-on': teamWindow.tab === tab.key }"
          @click="teamWindow.tab = tab.key"
        >
          {{ tab.name }}
          <i v-if="tab.key === 'reports' && teamWindow.waiting">
            {{ teamWindow.waiting }}
          </i>
        </button>
      </div>
      <b v-else class="team-title">Equipe</b>
    </template>
    <template #pill-icon>
      <Icon icon="i-lucide-users-round" class="size-4" />
    </template>

    <TeamReports v-if="teamWindow.tab === 'reports' && isMaster()" />
    <TeamActivity v-else-if="teamWindow.tab === 'activity'" />
    <TeamAuditor v-else-if="teamWindow.tab === 'auditor'" />
    <TeamAnnouncements v-else-if="teamWindow.tab === 'announcements'" />
    <TeamPeople v-else />
  </RottaWindow>
</template>

<style scoped>
.team-title {
  font-size: 0.875rem;
  font-weight: 650;
  color: var(--f-ink);
}

.team-tabs {
  display: inline-flex;
  gap: 0.125rem;
  padding: 0.1875rem;
  background: var(--f-field);
  border-radius: 0.75rem;
}

.team-tabs button {
  display: inline-flex;
  gap: 0.375rem;
  align-items: center;
  min-height: 1.75rem;
  padding: 0 0.875rem;
  font-size: 0.8125rem;
  font-weight: 550;
  color: var(--f-ink-2);
  white-space: nowrap;
  background: transparent;
  border: 0;
  border-radius: 0.5625rem;
  transition:
    background-color 150ms ease,
    color 150ms ease;
}

.team-tabs .is-on {
  color: var(--f-ink);
  background: var(--f-card);
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 1px 3px rgb(30 20 10 / 0.12);
}

.team-tabs i {
  display: grid;
  place-items: center;
  min-width: 1.125rem;
  height: 1.125rem;
  padding: 0 0.25rem;
  font-size: 0.6875rem;
  font-style: normal;
  font-weight: 700;
  color: #fff;
  background: var(--rotta-accent-bottom, #a45730);
  border-radius: 999px;
}

@media (max-width: 640px) {
  .team-tabs {
    max-width: 100%;
    overflow-x: auto;
    scrollbar-width: none;
  }

  .team-tabs button {
    flex-shrink: 0;
    padding: 0 0.625rem;
  }
}

@media (pointer: coarse) {
  .team-tabs button {
    min-height: 2.25rem;
  }
}
</style>
