import { computed, nextTick, ref } from 'vue';
import { useEventListener } from '@vueuse/core';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { LocalStorage } from 'shared/helpers/localStorage';
import { LOCAL_STORAGE_KEYS } from 'dashboard/constants/localStorage';
import { setColorTheme } from 'dashboard/helper/themeHelper';
import { DEFAULT_THEME, findTheme } from 'dashboard/helper/rottaThemes';

const FADE_CLASS = 'rotta-theme-fade';
const SOFT_CLASS = 'rotta-theme-soft';
const SOFT_DURATION = 700;

// Shared by the whole app: the picker, the sidebar and App.vue read the same.
const themeId = ref(DEFAULT_THEME);
const scheme = ref('auto');
const isDark = ref(false);

let softTimer = null;
let currentFade = null;

const setTheme = id => {
  const theme = findTheme(id);
  themeId.value = theme.id;
  const root = document.documentElement;
  // The default carries no attribute, so none of the theme rules apply to it.
  if (theme.id === DEFAULT_THEME) delete root.dataset.rottaTheme;
  else root.dataset.rottaTheme = theme.id;
};

/**
 * Runs a colour change as a cross-fade of the whole page. The browser
 * dissolves one picture into the other, so nothing is animated element by
 * element. Browsers without it get a plain transition on the colours.
 */
export const fadeColors = change => {
  const root = document.documentElement;
  if (typeof document.startViewTransition === 'function') {
    root.classList.add(FADE_CLASS);
    const fade = document.startViewTransition(async () => {
      change();
      await nextTick();
    });
    currentFade = fade;
    // A second pick cuts the first fade short; that is not an error.
    fade.ready.catch(() => {});
    fade.finished
      .catch(() => {})
      .finally(() => {
        if (currentFade === fade) root.classList.remove(FADE_CLASS);
      });
    return;
  }
  clearTimeout(softTimer);
  root.classList.add(SOFT_CLASS);
  // Reading a size makes the browser take note of the transition first.
  root.getBoundingClientRect();
  change();
  softTimer = setTimeout(
    () => root.classList.remove(SOFT_CLASS),
    SOFT_DURATION
  );
};

const readScheme = () => {
  scheme.value = LocalStorage.get(LOCAL_STORAGE_KEYS.COLOR_SCHEME) || 'auto';
  isDark.value = document.body.classList.contains('dark');
};

export function useRottaTheme() {
  const { updateUISettings } = useUISettings();

  // Before the first paint: the last choice made in this browser.
  const restoreTheme = () =>
    setTheme(LocalStorage.get(LOCAL_STORAGE_KEYS.ROTTA_THEME));

  // The choice belongs to the person, so it follows them to other devices.
  const loadSavedTheme = id => {
    const { id: saved } = findTheme(id);
    LocalStorage.set(LOCAL_STORAGE_KEYS.ROTTA_THEME, saved);
    if (saved !== themeId.value) setTheme(saved);
  };

  // The open tabs change colours together. The tab of the pick already saved it.
  const followOtherTabs = () =>
    useEventListener(window, 'storage', ({ key }) => {
      if (key !== LOCAL_STORAGE_KEYS.ROTTA_THEME) return;
      const id = LocalStorage.get(LOCAL_STORAGE_KEYS.ROTTA_THEME);
      if (id && id !== themeId.value) fadeColors(() => setTheme(id));
    });

  const pickTheme = id => {
    if (id === themeId.value) return;
    fadeColors(() => setTheme(id));
    LocalStorage.set(LOCAL_STORAGE_KEYS.ROTTA_THEME, id);
    updateUISettings({ rotta_theme: id });
  };

  const pickScheme = value => {
    if (value === scheme.value) return;
    LocalStorage.set(LOCAL_STORAGE_KEYS.COLOR_SCHEME, value);
    fadeColors(() => {
      setColorTheme(window.matchMedia('(prefers-color-scheme: dark)').matches);
      readScheme();
    });
  };

  return {
    themeId,
    theme: computed(() => findTheme(themeId.value)),
    scheme,
    isDark,
    readScheme,
    restoreTheme,
    loadSavedTheme,
    followOtherTabs,
    pickTheme,
    pickScheme,
  };
}
