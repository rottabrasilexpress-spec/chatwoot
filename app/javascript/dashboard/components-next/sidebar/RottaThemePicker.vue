<script setup>
import { computed, nextTick, ref, watch } from 'vue';
import { useI18n } from 'vue-i18n';
import { useEventListener } from '@vueuse/core';
import { useRottaTheme } from 'dashboard/composables/useRottaTheme';
import { ROTTA_THEMES } from 'dashboard/helper/rottaThemes';
import {
  CUSTOM_THEME,
  customTheme,
  startFrom,
} from 'dashboard/helper/rottaCustomTheme';
import RottaThemeCustom from './RottaThemeCustom.vue';
import RottaThemePreview from './RottaThemePreview.vue';
import TeleportWithDirection from 'dashboard/components-next/TeleportWithDirection.vue';

const props = defineProps({
  isCollapsed: { type: Boolean, default: false },
  isMobile: { type: Boolean, default: false },
  isMenuOpen: { type: Boolean, default: false },
});

const { t } = useI18n();
const {
  themeId,
  theme,
  scheme,
  isDark,
  hasCustomColors,
  customColors,
  readScheme,
  pickTheme,
  pickScheme,
} = useRottaTheme();

const isOpen = ref(false);
const isEditing = ref(false);
const triggerRef = ref(null);
const panelRef = ref(null);
const position = ref({});

const schemes = computed(() => [
  { id: 'light', label: t('ROTTA_THEME.LIGHT'), icon: 'i-ph-sun-fill' },
  { id: 'dark', label: t('ROTTA_THEME.DARK'), icon: 'i-ph-moon-fill' },
  { id: 'auto', label: t('ROTTA_THEME.AUTO'), icon: 'i-ph-circle-half-fill' },
]);

const mode = computed(() => (isDark.value ? 'dark' : 'light'));
const isCustom = computed(() => themeId.value === CUSTOM_THEME);
const title = computed(() =>
  t(isEditing.value ? 'ROTTA_THEME.CUSTOM.NAME' : 'ROTTA_THEME.TITLE')
);
// What the custom combination has, or would start with.
const custom = computed(() =>
  customTheme(
    hasCustomColors.value ? customColors.value : startFrom(themeId.value)
  )
);

// The thumbnails are painted with the colours of each theme, not with the
// tokens in use, in the light or dark version that is on screen.
const swatch = item => {
  const colors = item[mode.value];
  return Object.fromEntries(
    Object.entries(colors).map(([name, value]) => [`--p-${name}`, value])
  );
};

const customVars = computed(() => swatch(custom.value));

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

const edit = async () => {
  pickTheme(CUSTOM_THEME);
  isEditing.value = true;
  await nextTick();
  panelRef.value?.scrollTo?.({ top: 0 });
  panelRef.value
    ?.querySelector('.rotta-theme-panel__back')
    ?.focus({ preventScroll: true });
};

const backToList = async () => {
  isEditing.value = false;
  await nextTick();
  panelRef.value
    ?.querySelector('.rotta-theme-own')
    ?.focus({ preventScroll: true });
};

const open = async () => {
  readScheme();
  place();
  isEditing.value = false;
  isOpen.value = true;
  await nextTick();
  panelRef.value
    ?.querySelector('input[name="rotta-theme"]:checked')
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
    class="rotta-theme-trigger"
    :class="{ 'is-collapsed': isCollapsed, 'is-open': isOpen }"
    :title="t('ROTTA_THEME.TITLE')"
    :aria-label="t('ROTTA_THEME.TRIGGER', { name: theme.name })"
    aria-haspopup="dialog"
    :aria-expanded="isOpen"
    data-testid="rotta-theme-trigger"
    @click="toggle"
  >
    <span class="i-lucide-palette size-4 flex-shrink-0" aria-hidden="true" />
    <template v-if="!isCollapsed">
      <span class="flex-1 min-w-0 truncate text-start">
        {{ t('ROTTA_THEME.LABEL') }}
      </span>
      <span class="rotta-theme-dots" :style="swatch(theme)" aria-hidden="true">
        <i class="is-list" />
        <i class="is-out" />
        <i class="is-accent" />
      </span>
    </template>
  </button>

  <TeleportWithDirection>
    <div
      v-if="isOpen && isMobile"
      data-popover-backdrop
      class="fixed inset-0 z-[9990]"
    />
    <Transition name="rotta-theme-panel">
      <section
        v-if="isOpen"
        ref="panelRef"
        data-popover-content
        role="dialog"
        :aria-label="t('ROTTA_THEME.TITLE')"
        class="rotta-theme-panel"
        :class="{ 'is-sheet': isMobile, 'is-wide': isEditing }"
        :style="position"
      >
        <header class="rotta-theme-panel__head">
          <button
            v-if="isEditing"
            type="button"
            class="rotta-theme-panel__back"
            @click="backToList"
          >
            <span class="i-lucide-chevron-left size-4" aria-hidden="true" />
            {{ t('ROTTA_THEME.LABEL') }}
          </button>
          <h2>{{ title }}</h2>
          <button
            v-if="isMobile"
            type="button"
            class="rotta-theme-panel__done"
            @click="close"
          >
            {{ t('ROTTA_THEME.DONE') }}
          </button>
        </header>

        <fieldset class="rotta-theme-schemes">
          <legend class="sr-only">{{ t('ROTTA_THEME.SCHEME') }}</legend>
          <label
            v-for="item in schemes"
            :key="item.id"
            :class="{ 'is-on': scheme === item.id }"
          >
            <input
              type="radio"
              name="rotta-scheme"
              class="sr-only"
              :value="item.id"
              :checked="scheme === item.id"
              @change="pickScheme(item.id)"
            />
            <span :class="item.icon" class="size-3.5" aria-hidden="true" />
            {{ item.label }}
          </label>
        </fieldset>

        <RottaThemeCustom v-if="isEditing" :mode="mode" />

        <fieldset v-else class="rotta-theme-grid">
          <legend class="sr-only">{{ t('ROTTA_THEME.COMBINATION') }}</legend>
          <label
            v-for="item in ROTTA_THEMES"
            :key="item.id"
            class="rotta-theme-option"
            :class="{ 'is-on': themeId === item.id }"
            :title="item.hint"
            :data-theme="item.id"
            :style="swatch(item)"
          >
            <input
              type="radio"
              name="rotta-theme"
              class="sr-only"
              :value="item.id"
              :checked="themeId === item.id"
              @change="pickTheme(item.id)"
            />
            <RottaThemePreview :colors="item[mode]">
              <span class="rotta-theme-mini__check">
                <span class="i-ph-check-bold" />
              </span>
            </RottaThemePreview>
            <span class="rotta-theme-option__name">{{ item.name }}</span>
          </label>
        </fieldset>

        <button
          v-if="!isEditing"
          type="button"
          class="rotta-theme-own"
          :class="{ 'is-on': isCustom }"
          :style="customVars"
          :aria-pressed="isCustom"
          data-testid="rotta-theme-custom"
          @click="edit"
        >
          <RottaThemePreview :colors="custom[mode]" />
          <span class="rotta-theme-own__text">
            <strong>{{ t('ROTTA_THEME.CUSTOM.NAME') }}</strong>
            <span>{{ t('ROTTA_THEME.CUSTOM.HINT') }}</span>
          </span>
          <span class="i-lucide-chevron-right size-4" aria-hidden="true" />
        </button>
      </section>
    </Transition>
  </TeleportWithDirection>
</template>

<style scoped lang="scss">
$ease: cubic-bezier(0.23, 1, 0.32, 1);

.rotta-theme-trigger {
  display: flex;
  align-items: center;
  gap: 0.625rem;
  width: 100%;
  min-width: 0;
  height: 2.125rem;
  padding: 0 0.5rem;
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
    justify-content: center;
    width: 2.5rem;
    height: 2.5rem;
    padding: 0;
  }
}

/* Room for the finger, like the rows of Settings on iPhone. */
@media (max-width: 767px), (pointer: coarse) {
  .rotta-theme-trigger:not(.is-collapsed) {
    height: 44px;
  }
}

@media (hover: hover) {
  .rotta-theme-trigger:hover {
    color: rgb(var(--slate-12));
    background: var(--mac-hover);
  }
}

.rotta-theme-dots {
  display: inline-flex;
  flex-shrink: 0;

  i {
    width: 0.875rem;
    height: 0.875rem;
    border-radius: 999px;
    box-shadow:
      inset 0 0 0 0.5px rgb(0 0 0 / 0.22),
      0 0 0 1.5px var(--rotta-side-bg);
  }

  i + i {
    margin-inline-start: -0.25rem;
  }

  .is-list {
    background: var(--p-list);
  }

  .is-out {
    background: var(--p-out);
  }

  .is-accent {
    background: var(--p-accent);
  }
}

.rotta-theme-panel {
  position: fixed;
  inset-block-end: 0.75rem;
  z-index: 9991;
  display: flex;
  flex-direction: column;
  gap: 0.75rem;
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
    border-radius: 1.5rem 1.5rem 0 0;
    background: rgb(var(--solid-1));
    transform-origin: center bottom;
  }
}

.rotta-theme-panel__head {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 0.75rem;

  h2 {
    margin: 0;
    font-size: 0.9375rem;
    font-weight: 650;
    letter-spacing: -0.01em;
  }
}

/* "Pronto" stays at hand while the sheet scrolls. */
.is-sheet .rotta-theme-panel__head {
  position: sticky;
  inset-block-start: -1rem;
  z-index: 3;
  min-height: 3.125rem;
  margin: -1rem -1rem -0.5rem;
  padding: 1rem 1rem 0.625rem;
  background: rgb(var(--solid-1));
}

/* Room for each part with its colours beside it, like System Settings. */
.rotta-theme-panel.is-wide:not(.is-sheet) {
  width: 27rem;
  max-width: calc(100vw - 6rem);
}

.rotta-theme-panel__back {
  display: inline-flex;
  flex: 1 1 0;
  align-items: center;
  min-height: 1.75rem;
  margin-inline-start: -0.375rem;
  padding: 0 0.25rem;
  color: rgb(var(--blue-11));
  font-size: 0.8125rem;
  font-weight: 600;
  border-radius: 0.5rem;

  &:focus-visible {
    outline: 2px solid rgb(var(--brand));
  }

  /* Keeps the title in the middle when there is nothing on the other side. */
  & ~ h2:last-child {
    margin-inline-end: auto;
  }
}

.rotta-theme-panel__head:has(.rotta-theme-panel__back)::after {
  flex: 1 1 0;
  content: '';
}

.is-sheet .rotta-theme-panel__head:has(.rotta-theme-panel__back) {
  &::after {
    display: none;
  }

  .rotta-theme-panel__back {
    min-height: 44px;
    margin-block: -0.625rem;
    font-size: 1rem;
  }

  .rotta-theme-panel__done {
    flex: 1 1 0;
    text-align: end;
  }
}

.rotta-theme-own {
  display: flex;
  align-items: center;
  gap: 0.75rem;
  width: 100%;
  min-height: 3.75rem;
  padding: 0.5rem 0.625rem 0.5rem 0.5rem;
  color: rgb(var(--slate-12));
  text-align: start;
  background: rgb(var(--slate-12) / 0.05);
  border-radius: 0.875rem;
  transition:
    background-color 120ms ease,
    transform 180ms $ease;

  &:active {
    transform: scale(0.985);
  }

  &:focus-visible {
    outline: 2px solid rgb(var(--slate-12));
    outline-offset: 2px;
  }

  &.is-on {
    box-shadow: inset 0 0 0 2px var(--p-accent);
  }

  /* The same drawing, smaller as a whole. */
  .rotta-theme-mini {
    flex: 0 0 8.5rem;
    zoom: 0.62;
  }

  &.is-on .rotta-theme-mini {
    box-shadow: 0 0 0 1px rgb(var(--slate-12) / 0.14);
  }

  > [class^='i-'] {
    flex-shrink: 0;
    color: rgb(var(--slate-11));
  }
}

@media (hover: hover) {
  .rotta-theme-own:hover {
    background: rgb(var(--slate-12) / 0.08);
  }
}

.rotta-theme-own__text {
  display: flex;
  flex: 1 1 auto;
  flex-direction: column;
  min-width: 0;
  font-size: 0.75rem;
  line-height: 1.35;

  strong {
    font-size: 0.8125rem;
    font-weight: 600;
  }

  span {
    color: rgb(var(--slate-11));
  }
}

.rotta-theme-panel__done {
  min-height: 44px;
  margin-block: -0.625rem;
  padding: 0 0.5rem;
  color: rgb(var(--blue-11));
  font-size: 1rem;
  font-weight: 600;
}

.rotta-theme-schemes {
  display: grid;
  grid-template-columns: 1fr 1fr 1.3fr;
  gap: 0.125rem;
  padding: 0.125rem;
  margin: 0;
  background: rgb(var(--slate-12) / 0.07);
  border: 0;
  border-radius: 0.625rem;

  label {
    display: flex;
    align-items: center;
    justify-content: center;
    gap: 0.3125rem;
    min-height: 1.75rem;
    margin: 0;
    color: rgb(var(--slate-11));
    font-size: 0.75rem;
    font-weight: 500;
    cursor: pointer;
    border-radius: 0.5rem;
  }

  label.is-on {
    color: rgb(var(--slate-12));
    font-weight: 600;
    background: rgb(var(--solid-1));
    box-shadow:
      0 0 0 0.5px rgb(0 0 0 / 0.06),
      0 1px 3px rgb(0 0 0 / 0.12);
  }

  label:focus-within:has(:focus-visible) {
    outline: 2px solid rgb(var(--brand));
    outline-offset: 1px;
  }
}

.dark .rotta-theme-schemes label.is-on {
  background: rgb(var(--slate-12) / 0.18);
}

.is-sheet .rotta-theme-schemes label {
  min-height: 40px;
  font-size: 0.875rem;
}

.rotta-theme-grid {
  display: grid;
  grid-template-columns: repeat(2, minmax(0, 1fr));
  gap: 0.75rem 0.625rem;
  padding: 0;
  margin: 0;
  border: 0;
}

.is-sheet .rotta-theme-grid {
  grid-template-columns: repeat(3, minmax(0, 1fr));
}

.rotta-theme-option {
  display: flex;
  flex-direction: column;
  gap: 0.375rem;
  margin: 0;
  cursor: pointer;
}

.rotta-theme-option__name {
  color: rgb(var(--slate-12));
  font-size: 0.75rem;
  font-weight: 500;
  line-height: 1.25;
  text-align: center;
  text-wrap: balance;
}

.is-on .rotta-theme-option__name {
  font-weight: 650;
}

.rotta-theme-option:active .rotta-theme-mini {
  transform: scale(0.97);
}

.rotta-theme-option.is-on .rotta-theme-mini {
  box-shadow:
    0 0 0 2px var(--mac-glass-strong),
    0 0 0 4px var(--p-accent);
}

.rotta-theme-option:has(:focus-visible) .rotta-theme-mini {
  outline: 2px solid rgb(var(--slate-12));
  outline-offset: 5px;
}

.rotta-theme-mini__check {
  position: absolute;
  inset-block-start: 0.3125rem;
  inset-inline-end: 0.3125rem;
  display: grid;
  place-items: center;
  width: 1.125rem;
  height: 1.125rem;
  color: #fff;
  font-size: 0.625rem;
  background: var(--p-accent);
  border-radius: 999px;
  box-shadow: 0 0 0 1.5px #fff;
  opacity: 0;
  transform: scale(0.8);
  transition:
    opacity 180ms $ease,
    transform 180ms $ease;
}

.is-on .rotta-theme-mini__check {
  opacity: 1;
  transform: none;
}

.rotta-theme-panel-enter-active {
  transition:
    opacity 200ms $ease,
    transform 260ms $ease;
}

.rotta-theme-panel-leave-active {
  transition:
    opacity 140ms ease,
    transform 160ms ease;
}

.rotta-theme-panel-enter-from,
.rotta-theme-panel-leave-to {
  opacity: 0;
  transform: scale(0.96);

  &.is-sheet {
    opacity: 1;
    transform: translateY(100%);
  }
}

.is-sheet.rotta-theme-panel-enter-active {
  transition: transform 420ms cubic-bezier(0.32, 0.72, 0, 1);
}

.is-sheet.rotta-theme-panel-leave-active {
  transition: transform 240ms cubic-bezier(0.32, 0.72, 0, 1);
}

@media (prefers-reduced-motion: reduce) {
  .rotta-theme-panel-enter-from,
  .rotta-theme-panel-leave-to,
  .rotta-theme-panel-enter-from.is-sheet,
  .rotta-theme-panel-leave-to.is-sheet {
    opacity: 0;
    transform: none;
  }

  .rotta-theme-mini,
  .rotta-theme-mini__check {
    transition: none;
  }
}
</style>
