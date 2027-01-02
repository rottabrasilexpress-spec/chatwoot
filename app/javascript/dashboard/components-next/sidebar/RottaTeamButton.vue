<script setup>
import { computed, onMounted } from 'vue';
import RottaTeamAPI from 'dashboard/api/rottaTeam';
import RottaReportsAPI from 'dashboard/api/rottaReports';
import { loadAnnouncements } from 'dashboard/helper/rottaAnnouncements';
import { takeTraining } from 'dashboard/helper/rottaTraining';
import {
  isMaster,
  leads,
  openTeam,
  teamWindow,
} from 'dashboard/helper/rottaTeam';

// "Equipe", at the end of the menu, only for who leads. For the master the
// number is how many reports of the team are new.
defineProps({ isCollapsed: { type: Boolean, default: false } });
const emit = defineEmits(['opened']);

const label = computed(() => {
  const { waiting } = teamWindow;
  if (!waiting) return 'Equipe';
  return `Equipe, ${waiting} ${waiting === 1 ? 'relato novo' : 'relatos novos'}`;
});
const open = () => {
  openTeam();
  emit('opened');
};
onMounted(async () => {
  // For everybody, with or without the window.
  loadAnnouncements();
  try {
    const { data } = await RottaTeamAPI.me();
    teamWindow.role = data.role || '';
    teamWindow.can = data.can || null;
    teamWindow.skipNews = !!data.skip_news;
    takeTraining(data.training);
    teamWindow.known = true;
    if (!isMaster()) return;
    const { data: reports } = await RottaReportsAPI.unseen();
    teamWindow.waiting = reports.waiting || 0;
    // The notice on the phone opens the chat here.
    const { searchParams } = new URL(window.location.href);
    if (searchParams.get('painel') === 'relatos') openTeam('reports');
  } catch {
    // The chat works without the panel; it comes back with the next load.
  } finally {
    teamWindow.known = true;
  }
});
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <button
    v-if="leads()"
    type="button"
    class="rotta-team-trigger"
    :class="{ 'is-collapsed': isCollapsed }"
    :title="label"
    :aria-label="label"
    aria-haspopup="dialog"
    data-testid="rotta-team-trigger"
    @click="open"
  >
    <span
      class="i-lucide-users-round size-4 flex-shrink-0"
      aria-hidden="true"
    />
    <span v-if="!isCollapsed" class="flex-1 min-w-0 truncate text-start">
      Equipe
    </span>
    <i v-if="teamWindow.waiting">{{ teamWindow.waiting }}</i>
  </button>
</template>

<style scoped>
.rotta-team-trigger {
  position: relative;
  display: flex;
  gap: 0.625rem;
  align-items: center;
  width: 100%;
  min-width: 0;
  height: 2.125rem;
  padding: 0 0.5rem;
  font-size: 0.875rem;
  color: rgb(var(--slate-11));
  border-radius: 0.625rem;
  transition:
    color 120ms ease,
    background-color 120ms ease;
}

.rotta-team-trigger:active {
  background: var(--mac-press);
}

.rotta-team-trigger:focus-visible {
  outline: 2px solid rgb(var(--brand));
  outline-offset: 1px;
}

.rotta-team-trigger.is-collapsed {
  justify-content: center;
  width: 2.5rem;
  height: 2.5rem;
  padding: 0;
}

.rotta-team-trigger i {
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

.rotta-team-trigger.is-collapsed i {
  position: absolute;
  top: 0;
  inset-inline-end: 0;
}

/* Room for the finger, like the rows of Settings on iPhone. */
@media (max-width: 767px), (pointer: coarse) {
  .rotta-team-trigger:not(.is-collapsed) {
    height: 44px;
  }
}

@media (hover: hover) {
  .rotta-team-trigger:hover {
    color: rgb(var(--slate-12));
    background: var(--mac-hover);
  }
}
</style>
