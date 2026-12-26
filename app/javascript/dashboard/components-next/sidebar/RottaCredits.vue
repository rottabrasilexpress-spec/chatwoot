<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useEventListener } from '@vueuse/core';
import { useOpenRouterCredits } from 'dashboard/composables/useOpenRouterCredits';
import {
  CREDITS_URL,
  batteryFill,
  creditAmount,
  creditLevel,
  lastsKey,
  readingTime,
  shortAmount,
  showsMoney,
} from 'dashboard/helper/openRouterCredits';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';

const props = defineProps({
  isCollapsed: { type: Boolean, default: false },
  isMobile: { type: Boolean, default: false },
  isMenuOpen: { type: Boolean, default: false },
});

const { t } = useI18n();
const { credits, hasFailed, isLoading, refresh } = useOpenRouterCredits();

const isOpen = ref(false);
const triggerRef = ref(null);
const panelRef = ref(null);
const position = ref({});

const level = computed(() => creditLevel(credits.value));
const battery = computed(() => ({
  '--fill': batteryFill(credits.value).toFixed(3),
}));

const status = computed(() => {
  if (credits.value) return t(`ROTTA_CREDITS.LEVEL.${level.value}`);
  return t(isLoading.value ? 'ROTTA_CREDITS.LOADING' : 'ROTTA_CREDITS.NONE');
});
// Kelvin reads the amount in dollars; the other agents, the percentage.
const hasMoney = computed(() => showsMoney(credits.value));
const amount = computed(() => {
  if (!credits.value) return status.value;
  return hasMoney.value
    ? creditAmount(credits.value.remaining)
    : `${credits.value.percent}%`;
});
const narrowAmount = computed(() =>
  hasMoney.value ? shortAmount(credits.value.remaining) : amount.value
);
const lasts = computed(() => {
  const key = lastsKey(credits.value);
  return (
    key &&
    t(`ROTTA_CREDITS.${key}`, { days: Math.floor(credits.value.days_left) })
  );
});
const updated = computed(() => {
  const reading = readingTime(credits.value.updated_at);
  return t(
    reading.date ? 'ROTTA_CREDITS.UPDATED_ON' : 'ROTTA_CREDITS.UPDATED',
    reading
  );
});
const legend = computed(() =>
  ['good', 'medium', 'low'].map(id => ({
    id,
    label: t(`ROTTA_CREDITS.LEGEND.${id}`),
  }))
);

const place = () => {
  if (props.isMobile || !triggerRef.value) {
    position.value = {};
    return;
  }
  const sidebar = triggerRef.value.closest('aside') || triggerRef.value;
  position.value = {
    insetInlineStart: `${Math.round(sidebar.getBoundingClientRect().width) + 12}px`,
  };
};

const close = () => {
  if (!isOpen.value) return;
  const hadFocus = panelRef.value?.contains(document.activeElement);
  isOpen.value = false;
  if (hadFocus) triggerRef.value?.focus({ preventScroll: true });
};

const open = async () => {
  place();
  isOpen.value = true;
  await nextTick();
  panelRef.value
    ?.querySelector('.rotta-credits-refresh')
    ?.focus({ preventScroll: true });
};

const toggle = () => (isOpen.value ? close() : open());

useEventListener(document, 'keydown', event => {
  if (event.key !== 'Escape' || !isOpen.value) return;
  event.stopPropagation();
  close();
});

useEventListener(document, 'pointerdown', event => {
  if (!isOpen.value) return;
  if (panelRef.value?.contains(event.target)) return;
  if (triggerRef.value?.contains(event.target)) return;
  close();
});

useEventListener(window, 'resize', place);

watch(
  () => [props.isMenuOpen, props.isMobile, props.isCollapsed],
  () => {
    if (props.isMobile && !props.isMenuOpen) close();
    else place();
  },
  { flush: 'post' }
);
</script>

<template>
  <button
    ref="triggerRef"
    type="button"
    class="rotta-credits-trigger"
    :class="[`is-${level}`, { 'is-collapsed': isCollapsed, 'is-open': isOpen }]"
    :title="`${t('ROTTA_CREDITS.TITLE')}: ${amount}`"
    :aria-label="t('ROTTA_CREDITS.TRIGGER', { amount, status })"
    aria-haspopup="dialog"
    :aria-expanded="isOpen"
    data-testid="rotta-credits-trigger"
    @click="toggle"
  >
    <span class="rotta-battery" :style="battery" aria-hidden="true"><i /></span>
    <template v-if="!isCollapsed">
      <span class="flex-1 min-w-0 truncate text-start">
        {{ t('ROTTA_CREDITS.LABEL') }}
      </span>
      <span v-if="credits" class="rotta-credits-trigger__amount">
        {{ amount }}
      </span>
    </template>
    <span v-else-if="credits" class="rotta-credits-trigger__short">
      {{ narrowAmount }}
    </span>
  </button>

  <TeleportWithDirection>
    <div
      v-if="isOpen && isMobile"
      data-popover-backdrop
      class="fixed inset-0 z-[9990]"
    />
    <Transition name="rotta-credits-panel">
      <section
        v-if="isOpen"
        ref="panelRef"
        data-popover-content
        role="dialog"
        :aria-label="t('ROTTA_CREDITS.TITLE')"
        class="rotta-credits-panel"
        :class="[`is-${level}`, { 'is-sheet': isMobile }]"
        :style="position"
      >
        <header class="rotta-credits-panel__head">
          <h2>{{ t('ROTTA_CREDITS.TITLE') }}</h2>
          <button
            v-if="isMobile"
            type="button"
            class="rotta-credits-panel__done"
            @click="close"
          >
            {{ t('ROTTA_CREDITS.DONE') }}
          </button>
        </header>

        <div class="rotta-credits-balance" aria-live="polite">
          <span
            class="rotta-battery is-big"
            :style="battery"
            aria-hidden="true"
          >
            <i />
          </span>
          <div class="min-w-0">
            <strong>{{ amount }}</strong>
            <span v-if="credits" class="rotta-credits-balance__status">
              {{ status }}
            </span>
          </div>
        </div>
        <p v-if="lasts" class="rotta-credits-panel__lasts">{{ lasts }}</p>

        <dl v-if="hasMoney" class="rotta-credits-facts">
          <div>
            <dt>{{ t('ROTTA_CREDITS.TODAY') }}</dt>
            <dd>{{ creditAmount(credits.spent_today || 0) }}</dd>
          </div>
          <div v-if="credits.daily_average">
            <dt>{{ t('ROTTA_CREDITS.AVERAGE') }}</dt>
            <dd>{{ creditAmount(credits.daily_average) }}</dd>
          </div>
        </dl>
        <p
          v-if="credits && !credits.daily_average"
          class="rotta-credits-panel__note"
        >
          {{ t(hasMoney ? 'ROTTA_CREDITS.ESTIMATE' : 'ROTTA_CREDITS.FULL') }}
        </p>

        <ul
          class="rotta-credits-legend"
          :aria-label="t('ROTTA_CREDITS.LEGEND_TITLE')"
        >
          <li v-for="item in legend" :key="item.id" :class="`is-${item.id}`">
            {{ item.label }}
          </li>
        </ul>

        <p v-if="hasFailed" class="rotta-credits-panel__error" role="alert">
          {{
            t(credits ? 'ROTTA_CREDITS.FAILED' : 'ROTTA_CREDITS.FAILED_EMPTY')
          }}
        </p>

        <footer class="rotta-credits-panel__foot">
          <span class="rotta-credits-panel__time">
            {{ credits ? updated : '' }}
          </span>
          <button
            type="button"
            class="rotta-credits-refresh"
            :aria-disabled="isLoading"
            data-testid="rotta-credits-refresh"
            @click="refresh"
          >
            <span
              class="i-lucide-refresh-cw size-3.5"
              :class="{ 'is-spinning': isLoading }"
              aria-hidden="true"
            />
            {{
              t(
                isLoading ? 'ROTTA_CREDITS.REFRESHING' : 'ROTTA_CREDITS.REFRESH'
              )
            }}
          </button>
        </footer>

        <a
          v-if="hasMoney"
          class="rotta-credits-add"
          :href="CREDITS_URL"
          target="_blank"
          rel="noopener noreferrer"
        >
          {{ t('ROTTA_CREDITS.ADD') }}
          <span class="i-lucide-arrow-up-right size-4" aria-hidden="true" />
        </a>
      </section>
    </Transition>
  </TeleportWithDirection>
</template>

<style scoped lang="scss">
$ease: cubic-bezier(0.23, 1, 0.32, 1);

/* Measured on the menu of every colour theme: 5:1 for the text, 3:1 for the
   battery. The shared amber is too light for the sand menu. */
.is-good {
  --level: rgb(64 128 120);
  --level-text: rgb(40 92 85);
}

.is-medium {
  --level: rgb(158 110 40);
  --level-text: rgb(106 76 28);
}

.is-low,
.is-empty {
  --level: rgb(162 83 83);
  --level-text: rgb(140 58 58);
}

.dark {
  .is-good {
    --level: rgb(78 140 132);
    --level-text: rgb(128 182 174);
  }

  .is-medium {
    --level: rgb(190 160 105);
    --level-text: rgb(207 174 115);
  }

  .is-low,
  .is-empty {
    --level: rgb(186 104 104);
    --level-text: rgb(214 146 146);
  }
}

.is-unknown {
  --level: transparent;
  --level-text: rgb(var(--slate-11));
}

/* The battery of the menu bar: it fills, empties and changes colour. */
.rotta-battery {
  position: relative;
  flex-shrink: 0;
  width: 1.375rem;
  height: 0.75rem;
  margin-inline-end: 0.125rem;
  padding: 1.5px;
  border: 1px solid rgb(var(--slate-11) / 0.6);
  border-radius: 0.25rem;

  &::after {
    position: absolute;
    inset-block: 28%;
    inset-inline-end: -3px;
    width: 1.5px;
    content: '';
    background: rgb(var(--slate-11) / 0.6);
    border-radius: 0 1px 1px 0;
  }

  i {
    display: block;
    width: 100%;
    height: 100%;
    background: var(--level);
    border-radius: 0.125rem;
    transform: scaleX(var(--fill));
    transform-origin: left center;
    transition:
      transform 480ms $ease,
      background-color 480ms ease;
  }

  &.is-big {
    width: 3.25rem;
    height: 1.625rem;
    margin-inline-end: 0.25rem;
    padding: 2.5px;
    border-width: 1.5px;
    border-radius: 0.5rem;

    &::after {
      inset-inline-end: -5px;
      width: 2.5px;
      border-radius: 0 2px 2px 0;
    }

    i {
      border-radius: 0.25rem;
    }
  }
}

.rotta-credits-trigger {
  display: flex;
  align-items: center;
  gap: 0.375rem;
  width: 100%;
  min-width: 0;
  height: 2.125rem;
  padding: 0 0.5rem 0 0.375rem;
  color: rgb(var(--slate-11));
  font-size: 0.875rem;
  border-radius: 0.625rem;
  transition:
    color 120ms ease,
    background-color 120ms ease;

  &.is-open {
    color: rgb(var(--slate-12));
    background: var(--mac-hover);
  }

  &:active {
    background: var(--mac-press);
  }

  &:focus-visible {
    outline: 2px solid rgb(var(--brand));
    outline-offset: 1px;
  }

  &.is-collapsed {
    flex-direction: column;
    justify-content: center;
    gap: 0.1875rem;
    width: 2.5rem;
    height: 2.75rem;
    padding: 0;
  }
}

.rotta-credits-trigger__amount,
.rotta-credits-trigger__short {
  flex-shrink: 0;
  color: var(--level-text);
  font-weight: 600;
  font-variant-numeric: tabular-nums;
}

.rotta-credits-trigger__amount {
  font-size: 0.8125rem;
}

.rotta-credits-trigger__short {
  font-size: 0.6875rem;
  line-height: 1;
}

@media (max-width: 767px), (pointer: coarse) {
  .rotta-credits-trigger:not(.is-collapsed) {
    height: 44px;
  }
}

@media (hover: hover) {
  .rotta-credits-trigger:hover {
    color: rgb(var(--slate-12));
    background: var(--mac-hover);
  }
}

.rotta-credits-panel {
  position: fixed;
  inset-block-end: 0.75rem;
  z-index: 9991;
  display: flex;
  flex-direction: column;
  width: 19rem;
  max-height: calc(100dvh - 1.5rem);
  padding: 0.875rem;
  overflow-y: auto;
  overscroll-behavior: contain;
  color: rgb(var(--slate-12));
  background: var(--mac-glass-strong);
  border-radius: 1.125rem;
  box-shadow:
    inset 0 0 0 0.5px var(--mac-hairline),
    var(--mac-shadow-pop);
  transform-origin: left bottom;
  backdrop-filter: blur(32px) saturate(160%);
  -webkit-backdrop-filter: blur(32px) saturate(160%);

  &.is-sheet {
    inset-inline: 0;
    inset-block-end: 0;
    width: auto;
    max-height: 80dvh;
    padding: 1rem 1rem calc(1rem + env(safe-area-inset-bottom));
    background: rgb(var(--solid-1));
    border-radius: 1.5rem 1.5rem 0 0;
    transform-origin: center bottom;
  }

  p {
    margin: 0;
  }
}

.rotta-credits-panel__head {
  display: flex;
  align-items: center;
  justify-content: space-between;

  h2 {
    margin: 0;
    font-size: 0.9375rem;
    font-weight: 650;
    letter-spacing: -0.01em;
  }
}

.rotta-credits-panel__done {
  min-height: 44px;
  margin-block: -0.625rem;
  padding: 0 0.5rem;
  color: rgb(var(--blue-11));
  font-size: 1rem;
  font-weight: 600;
}

.rotta-credits-balance {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  margin-block-start: 0.875rem;

  strong {
    display: block;
    font-size: 1.625rem;
    font-weight: 650;
    font-variant-numeric: tabular-nums;
    line-height: 1.15;
    letter-spacing: -0.02em;
  }
}

.rotta-credits-balance__status {
  display: block;
  color: var(--level-text);
  font-size: 0.8125rem;
  font-weight: 600;
  line-height: 1.35;
}

.rotta-credits-panel__lasts {
  margin-block-start: 0.625rem !important;
  color: rgb(var(--slate-12));
  font-size: 0.8125rem;
  line-height: 1.4;
}

.rotta-credits-facts {
  display: flex;
  flex-direction: column;
  margin: 0.75rem 0 0;
  padding: 0 0.75rem;
  background: rgb(var(--slate-12) / 0.05);
  border-radius: 0.75rem;

  div {
    display: flex;
    align-items: center;
    justify-content: space-between;
    min-height: 2.125rem;
    font-size: 0.8125rem;
  }

  div + div {
    border-block-start: 0.5px solid rgb(var(--slate-12) / 0.12);
  }

  dt {
    color: rgb(var(--slate-11));
  }

  dd {
    margin: 0;
    font-weight: 600;
    font-variant-numeric: tabular-nums;
  }
}

.rotta-credits-panel__note {
  margin-block-start: 0.5rem !important;
  color: rgb(var(--slate-11));
  font-size: 0.75rem;
  line-height: 1.4;
}

.rotta-credits-legend {
  display: flex;
  flex-wrap: wrap;
  gap: 0.25rem 0.75rem;
  margin: 0.75rem 0 0;
  padding: 0;
  color: rgb(var(--slate-11));
  font-size: 0.75rem;
  list-style: none;

  li {
    display: inline-flex;
    align-items: center;
    gap: 0.3125rem;
    white-space: nowrap;
  }

  li::before {
    width: 0.5rem;
    height: 0.5rem;
    content: '';
    background: var(--level);
    border-radius: 999px;
  }
}

.rotta-credits-panel__error {
  margin-block-start: 0.75rem !important;
  padding: 0.5rem 0.625rem;
  color: rgb(var(--amber-11));
  font-size: 0.75rem;
  line-height: 1.4;
  background: rgb(var(--amber-9) / 0.14);
  border-radius: 0.625rem;
}

.rotta-credits-panel__foot {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.5rem;
  margin-block-start: 0.75rem;
}

.rotta-credits-panel__time {
  min-width: 0;
  color: rgb(var(--slate-11));
  font-size: 0.75rem;
  font-variant-numeric: tabular-nums;
}

.rotta-credits-refresh {
  display: inline-flex;
  flex-shrink: 0;
  align-items: center;
  gap: 0.375rem;
  min-height: 2rem;
  padding: 0 0.75rem;
  color: rgb(var(--slate-12));
  font-size: 0.8125rem;
  font-weight: 600;
  background: rgb(var(--slate-12) / 0.08);
  border-radius: 999px;
  transition:
    background-color 120ms ease,
    transform 160ms $ease;

  &:active {
    transform: scale(0.97);
  }

  &:focus-visible {
    outline: 2px solid rgb(var(--brand));
    outline-offset: 1px;
  }

  .is-spinning {
    animation: rotta-credits-spin 800ms linear infinite;
  }
}

.rotta-credits-add {
  display: flex;
  align-items: center;
  justify-content: space-between;
  min-height: 2.25rem;
  margin-block-start: 0.75rem;
  padding-block-start: 0.375rem;
  color: rgb(var(--blue-11));
  font-size: 0.8125rem;
  font-weight: 600;
  border-block-start: 0.5px solid rgb(var(--slate-12) / 0.12);

  &:focus-visible {
    outline: 2px solid rgb(var(--brand));
    outline-offset: 2px;
  }
}

.is-sheet {
  .rotta-credits-refresh,
  .rotta-credits-add {
    min-height: 44px;
  }

  .rotta-credits-refresh {
    padding: 0 1rem;
  }
}

@media (hover: hover) {
  .rotta-credits-refresh:hover {
    background: rgb(var(--slate-12) / 0.12);
  }

  .rotta-credits-add:hover {
    color: rgb(var(--slate-12));
  }
}

@keyframes rotta-credits-spin {
  to {
    transform: rotate(360deg);
  }
}

.rotta-credits-panel-enter-active {
  transition:
    opacity 200ms $ease,
    transform 260ms $ease;
}

.rotta-credits-panel-leave-active {
  transition:
    opacity 140ms ease,
    transform 160ms ease;
}

.rotta-credits-panel-enter-from,
.rotta-credits-panel-leave-to {
  opacity: 0;
  transform: scale(0.96);

  &.is-sheet {
    opacity: 1;
    transform: translateY(100%);
  }
}

.is-sheet.rotta-credits-panel-enter-active {
  transition: transform 420ms cubic-bezier(0.32, 0.72, 0, 1);
}

.is-sheet.rotta-credits-panel-leave-active {
  transition: transform 240ms cubic-bezier(0.32, 0.72, 0, 1);
}

@media (prefers-reduced-motion: reduce) {
  .rotta-battery i {
    transition: none;
  }

  .rotta-credits-refresh .is-spinning {
    animation-duration: 2s;
  }

  .rotta-credits-panel-enter-from,
  .rotta-credits-panel-leave-to,
  .rotta-credits-panel-enter-from.is-sheet,
  .rotta-credits-panel-leave-to.is-sheet {
    opacity: 0;
    transform: none;
  }
}
</style>
