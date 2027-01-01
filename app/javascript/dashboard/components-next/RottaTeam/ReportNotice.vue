<script setup>
import { computed } from 'vue';
import Icon from 'dashboard/components-next/icon/Icon.vue';
import { kindOf } from 'dashboard/helper/rottaReport';
import { openTeam, teamWindow } from 'dashboard/helper/rottaTeam';

// A report has just arrived: only the master sees it. It stays until he looks
// or puts it aside, and the number on "Equipe" remains either way.
const report = computed(() => teamWindow.notice || {});
const close = () => {
  teamWindow.notice = null;
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <Teleport to="body">
    <aside class="rotta-fin rnote" role="status">
      <span class="rnote__icon"><Icon :icon="kindOf(report.kind).icon" /></span>
      <div class="rnote__body">
        <b>{{ report.by }} enviou um relato</b>
        <p>{{ report.message }}</p>
        <div>
          <button
            type="button"
            class="fin-btn is-main"
            @click="openTeam('reports')"
          >
            Ver relato
          </button>
          <button type="button" class="fin-btn" @click="close">Depois</button>
        </div>
      </div>
    </aside>
  </Teleport>
</template>

<style scoped>
.rnote {
  position: fixed;
  inset-inline-end: 1rem;
  bottom: calc(1rem + env(safe-area-inset-bottom));
  z-index: 9990;
  display: flex;
  gap: 0.75rem;
  width: min(23rem, calc(100vw - 2rem));
  padding: 0.875rem;
  font-size: 0.875rem;
  color: var(--f-ink-2);
  background: var(--f-card);
  border-radius: 1.125rem;
  box-shadow:
    0 0 0 0.5px var(--f-line),
    0 12px 32px rgb(30 20 10 / 0.22);
  animation: rnote-in 260ms cubic-bezier(0.23, 1, 0.32, 1);
}

.rnote__icon {
  display: grid;
  flex-shrink: 0;
  place-items: center;
  width: 2.25rem;
  height: 2.25rem;
  font-size: 1.125rem;
  color: #fff;
  background: var(--rotta-accent-bottom, #a45730);
  border-radius: 0.625rem;
}

.rnote__body {
  flex: 1;
  min-width: 0;
}

.rnote b {
  font-weight: 650;
  color: var(--f-ink);
}

.rnote p {
  display: -webkit-box;
  margin: 0.125rem 0 0.625rem;
  overflow: hidden;
  line-height: 1.45;
  overflow-wrap: anywhere;
  -webkit-line-clamp: 3;
  -webkit-box-orient: vertical;
}

.rnote__body > div {
  display: flex;
  gap: 0.5rem;
}

@keyframes rnote-in {
  from {
    opacity: 0;
    transform: translateY(0.75rem);
  }
}

@media (max-width: 767px) {
  .rnote {
    top: calc(0.75rem + env(safe-area-inset-top));
    bottom: auto;
  }
}

@media (pointer: coarse) {
  .rnote .fin-btn.fin-btn {
    min-height: 2.75rem;
  }
}

@media (prefers-reduced-motion: reduce) {
  .rnote {
    animation: none;
  }
}
</style>
