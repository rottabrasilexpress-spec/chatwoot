<script setup>
import { computed } from 'vue';
import { useUISettings } from 'dashboard/composables/useUISettings';
import {
  LAST_RELEASE,
  pendingReleases,
} from 'dashboard/components-next/RottaNews/newsConfig';
import { daysAgo } from 'dashboard/components-next/RottaNews/releaseInfo';
import { openNews } from 'dashboard/helper/rottaNews';

// "Novidades", at the end of the menu. It stands out for a few days after each
// update, and counts the ones the person has not seen.
defineProps({ isCollapsed: { type: Boolean, default: false } });
const emit = defineEmits(['opened']);

const FRESH_FOR = 3;
const { uiSettings } = useUISettings();
const pending = computed(() => pendingReleases(uiSettings.value).length);
const age = daysAgo(LAST_RELEASE);
const isFresh = computed(() => pending.value > 0 || age < FRESH_FOR);
const badge = computed(() => {
  if (pending.value)
    return pending.value === 1 ? '1 nova' : `${pending.value} novas`;
  return ['Hoje', 'Ontem'][age] || '';
});
const label = computed(() =>
  pending.value ? `Novidades, ${badge.value}` : 'Novidades'
);
const open = () => {
  openNews();
  emit('opened');
};
</script>

<!-- eslint-disable vue/no-bare-strings-in-template, @intlify/vue-i18n/no-raw-text -->
<template>
  <button
    type="button"
    class="rotta-news-trigger"
    :class="{
      'is-collapsed': isCollapsed,
      'is-fresh': isFresh,
      'is-pending': pending,
    }"
    :title="label"
    :aria-label="label"
    data-testid="rotta-news-trigger"
    @click="open"
  >
    <span class="i-lucide-gift size-4 flex-shrink-0" aria-hidden="true" />
    <span v-if="!isCollapsed" class="flex-1 min-w-0 truncate text-start">
      Novidades
    </span>
    <i v-if="!isCollapsed && badge">{{ badge }}</i>
    <i v-else-if="isCollapsed && isFresh" class="is-dot" aria-hidden="true" />
  </button>
</template>

<style scoped lang="scss">
.rotta-news-trigger {
  position: relative;
  display: flex;
  gap: 0.625rem;
  align-items: center;
  width: 100%;
  min-width: 0;
  height: 2.125rem;
  margin-bottom: 0.125rem;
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

  &.is-fresh {
    font-weight: 550;
    color: var(--rotta-accent-ink, #994f2b);
    background: rgb(var(--rotta-accent-rgb, 176 98 58) / 0.13);
  }

  i {
    padding: 0.0625rem 0.4375rem;
    font-size: 0.6875rem;
    font-style: normal;
    font-weight: 650;
    line-height: 1rem;
    background: rgb(var(--rotta-accent-rgb, 176 98 58) / 0.16);
    border-radius: 999px;
  }

  &.is-pending i {
    color: #fff;
    background: var(--rotta-accent-bottom, #a45730);
  }

  i.is-dot {
    position: absolute;
    top: 0.375rem;
    inset-inline-end: 0.375rem;
    width: 0.5rem;
    height: 0.5rem;
    padding: 0;
    background: var(--rotta-accent-bottom, #a45730);
  }
}

:global(.dark .rotta-news-trigger.is-fresh) {
  color: var(--rotta-accent-ink, #eeb698);
}

/* Room for the finger, like the rows of Settings on iPhone. */
@media (max-width: 767px), (pointer: coarse) {
  .rotta-news-trigger:not(.is-collapsed) {
    height: 44px;
  }
}

@media (hover: hover) {
  .rotta-news-trigger:not(.is-fresh):hover {
    color: rgb(var(--slate-12));
    background: var(--mac-hover);
  }

  .rotta-news-trigger.is-fresh:hover {
    background: rgb(var(--rotta-accent-rgb, 176 98 58) / 0.2);
  }
}
</style>
