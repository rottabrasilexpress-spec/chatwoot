<script setup>
import { computed, onMounted } from 'vue';
import RottaReportsAPI from 'dashboard/api/rottaReports';
import { openReport, reportWindow } from 'dashboard/helper/rottaReport';

// "Relatar problema", at the end of the menu. The number is how many answers the
// person has not read yet.
defineProps({ isCollapsed: { type: Boolean, default: false } });
const emit = defineEmits(['opened']);

const label = computed(() =>
  reportWindow.unseen
    ? `Relatar problema, ${reportWindow.unseen} com resposta nova`
    : 'Relatar problema'
);
const open = () => {
  openReport(reportWindow.unseen ? 'list' : 'new');
  emit('opened');
};
onMounted(async () => {
  try {
    const { data } = await RottaReportsAPI.unseen();
    reportWindow.unseen = data.count;
  } catch {
    // The button works without the number.
  }
});
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <button
    type="button"
    class="rotta-report-trigger"
    :class="{ 'is-collapsed': isCollapsed }"
    :title="label"
    :aria-label="label"
    data-testid="rotta-report-trigger"
    @click="open"
  >
    <span class="i-lucide-bug size-4 flex-shrink-0" aria-hidden="true" />
    <span v-if="!isCollapsed" class="flex-1 min-w-0 truncate text-start">
      Relatar problema
    </span>
    <i v-if="reportWindow.unseen">{{ reportWindow.unseen }}</i>
  </button>
</template>

<style scoped lang="scss">
.rotta-report-trigger {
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

  &:active {
    background: var(--mac-press);
  }

  &:focus-visible {
    outline: 2px solid rgb(var(--brand));
    outline-offset: 1px;
  }

  &.is-collapsed {
    justify-content: center;
    width: 2.5rem;
    height: 2.5rem;
    padding: 0;
  }

  i {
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

  &.is-collapsed i {
    position: absolute;
    top: 0;
    inset-inline-end: 0;
  }
}

/* Room for the finger, like the rows of Settings on iPhone. */
@media (max-width: 767px), (pointer: coarse) {
  .rotta-report-trigger:not(.is-collapsed) {
    height: 44px;
  }
}

@media (hover: hover) {
  .rotta-report-trigger:hover {
    color: rgb(var(--slate-12));
    background: var(--mac-hover);
  }
}
</style>
