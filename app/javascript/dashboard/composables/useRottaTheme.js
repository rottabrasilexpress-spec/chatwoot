import { computed, nextTick, ref } from 'vue';
import { useEventListener } from '@vueuse/core';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { LocalStorage } from 'shared/helpers/localStorage';
import { LOCAL_STORAGE_KEYS } from 'dashboard/constants/localStorage';
import { setColorTheme } from 'dashboard/helper/themeHelper';
import { DEFAULT_THEME, findTheme } from 'dashboard/helper/rottaThemes';
import {
  CUSTOM_THEME,
  cleanColors,
  customTheme,
  startFrom,
} from 'dashboard/helper/rottaCustomTheme';
import { THEME_BASE } from 'dashboard/helper/rottaThemeBase';
import { themeRules } from 'dashboard/helper/rottaThemeTokens';

const FADE_CLASS = 'rotta-theme-fade';
const SOFT_CLASS = 'rotta-theme-soft';
const SOFT_DURATION = 700;
const STYLE_ID = 'rotta-custom-theme';

// Shared by the whole app: the picker, the sidebar and App.vue read the same.
const themeId = ref(DEFAULT_THEME);
// The picks of the custom combination; null until the person makes one. They
// change at the click. The page follows a moment later, with the fade, so what
// it shows is kept apart: a quick second pick must not miss the first.
const customColors = ref(null);
const paintedColors = ref(null);
const scheme = ref('auto');
const isDark = ref(false);

let softTimer = null;
let currentFade = null;

const themeOf = id =>
  id === CUSTOM_THEME ? customTheme(paintedColors.value) : findTheme(id);

// The ready combinations come in rotta-themes.css. The custom one is worked out
// here, by the same rules, each time a colour changes.
const paintCustom = () => {
  let style = document.getElementById(STYLE_ID);
  if (!style) {
    style = document.createElement('style');
    style.id = STYLE_ID;
    document.head.append(style);
  }
  style.textContent = themeRules(themeOf(CUSTOM_THEME), THEME_BASE).join('\n');
};

const setTheme = id => {
  paintedColors.value = customColors.value;
  const theme = themeOf(id);
  if (theme.id === CUSTOM_THEME) paintCustom();
  themeId.value = theme.id;
  const root = document.documentElement;
  // The default carries no attribute, so none of the theme rules apply to it.
  if (theme.id === DEFAULT_THEME) delete root.dataset.rottaTheme;
  else root.dataset.rottaTheme = theme.id;
};

const storedColors = () => {
  const colors = LocalStorage.get(LOCAL_STORAGE_KEYS.ROTTA_CUSTOM_COLORS);
  return colors ? cleanColors(colors) : null;
};
const sameColors = (a, b) => JSON.stringify(a) === JSON.stringify(b);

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
  const restoreTheme = () => {
    customColors.value = storedColors();
    setTheme(LocalStorage.get(LOCAL_STORAGE_KEYS.ROTTA_THEME));
  };

  // The choice belongs to the person, so it follows them to other devices.
  const loadSavedTheme = (id, savedColors) => {
    const colors = savedColors ? cleanColors(savedColors) : null;
    const { id: saved } = themeOf(id);
    const isSame =
      saved === themeId.value &&
      (saved !== CUSTOM_THEME || sameColors(colors, paintedColors.value));
    customColors.value = colors;
    if (colors)
      LocalStorage.set(LOCAL_STORAGE_KEYS.ROTTA_CUSTOM_COLORS, colors);
    else LocalStorage.remove(LOCAL_STORAGE_KEYS.ROTTA_CUSTOM_COLORS);
    LocalStorage.set(LOCAL_STORAGE_KEYS.ROTTA_THEME, saved);
    if (!isSame) setTheme(saved);
  };

  // The open tabs change colours together. The tab of the pick already saved it.
  const followOtherTabs = () =>
    useEventListener(window, 'storage', ({ key }) => {
      const { ROTTA_THEME, ROTTA_CUSTOM_COLORS } = LOCAL_STORAGE_KEYS;
      if (![ROTTA_THEME, ROTTA_CUSTOM_COLORS].includes(key)) return;
      const id = LocalStorage.get(ROTTA_THEME);
      const colors = storedColors() || customColors.value;
      const repaint =
        id === CUSTOM_THEME && !sameColors(colors, paintedColors.value);
      customColors.value = colors;
      if (id && (id !== themeId.value || repaint))
        fadeColors(() => setTheme(id));
    });

  // The colours go first: another tab that hears about the theme finds them.
  const applyColors = colors => {
    LocalStorage.set(LOCAL_STORAGE_KEYS.ROTTA_CUSTOM_COLORS, colors);
    LocalStorage.set(LOCAL_STORAGE_KEYS.ROTTA_THEME, CUSTOM_THEME);
    customColors.value = colors;
    fadeColors(() => setTheme(CUSTOM_THEME));
    updateUISettings({
      rotta_theme: CUSTOM_THEME,
      rotta_custom_colors: colors,
    });
  };

  const pickTheme = id => {
    if (id === themeId.value) return;
    // The first custom combination starts from the colours on screen.
    if (id === CUSTOM_THEME) {
      applyColors(customColors.value || startFrom(themeId.value));
      return;
    }
    fadeColors(() => setTheme(id));
    LocalStorage.set(LOCAL_STORAGE_KEYS.ROTTA_THEME, id);
    updateUISettings({ rotta_theme: id });
  };

  const pickColor = (part, option) => {
    const current = cleanColors(customColors.value);
    if (current[part] === option) return;
    applyColors(cleanColors({ ...current, [part]: option }));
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
    theme: computed(() => themeOf(themeId.value)),
    customColors: computed(() => cleanColors(customColors.value)),
    hasCustomColors: computed(() => customColors.value !== null),
    scheme,
    isDark,
    readScheme,
    restoreTheme,
    loadSavedTheme,
    followOtherTabs,
    pickTheme,
    pickColor,
    applyColors,
    pickScheme,
  };
}
