import { useRottaTheme } from '../useRottaTheme';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { LocalStorage } from 'shared/helpers/localStorage';
import { ROTTA_THEMES } from 'dashboard/helper/rottaThemes';
import { CUSTOM_STARTS } from 'dashboard/helper/rottaCustomTheme';

vi.mock('dashboard/composables/useUISettings');

const root = document.documentElement;
const updateUISettings = vi.fn();

describe('useRottaTheme', () => {
  beforeEach(() => {
    updateUISettings.mockClear();
    useUISettings.mockReturnValue({ updateUISettings });
    window.matchMedia = vi.fn().mockReturnValue({ matches: false });
    LocalStorage.clearAll();
    delete document.startViewTransition;
    useRottaTheme().loadSavedTheme('atual');
  });

  it('keeps the current colours as the default, without any attribute', () => {
    const { restoreTheme, themeId } = useRottaTheme();
    restoreTheme();
    expect(themeId.value).toBe('atual');
    expect(root.dataset.rottaTheme).toBeUndefined();
  });

  it('applies, remembers and saves the picked colours', () => {
    const { pickTheme, themeId } = useRottaTheme();
    pickTheme('nevoa');
    expect(themeId.value).toBe('nevoa');
    expect(root.dataset.rottaTheme).toBe('nevoa');
    expect(LocalStorage.get('rotta_theme')).toBe('nevoa');
    expect(updateUISettings).toHaveBeenCalledWith({ rotta_theme: 'nevoa' });
  });

  it('goes back to the default by removing the attribute', () => {
    const { pickTheme } = useRottaTheme();
    pickTheme('argila');
    pickTheme('atual');
    expect(root.dataset.rottaTheme).toBeUndefined();
    expect(updateUISettings).toHaveBeenLastCalledWith({ rotta_theme: 'atual' });
  });

  it('does nothing when the same colours are picked again', () => {
    const { pickTheme } = useRottaTheme();
    pickTheme('atual');
    expect(updateUISettings).not.toHaveBeenCalled();
  });

  it('follows the colours picked in another tab, without saving again', () => {
    const { followOtherTabs, themeId } = useRottaTheme();
    const stop = followOtherTabs();
    LocalStorage.set('rotta_theme', 'noite');
    window.dispatchEvent(new StorageEvent('storage', { key: 'rotta_theme' }));
    expect(themeId.value).toBe('noite');
    expect(root.dataset.rottaTheme).toBe('noite');

    window.dispatchEvent(new StorageEvent('storage', { key: 'color_scheme' }));
    LocalStorage.clearAll();
    window.dispatchEvent(new StorageEvent('storage', { key: 'rotta_theme' }));
    expect(themeId.value).toBe('noite');
    expect(updateUISettings).not.toHaveBeenCalled();
    stop();
  });

  it('uses the colours saved for the person when they sign in', () => {
    LocalStorage.set('rotta_theme', 'argila');
    const { restoreTheme, loadSavedTheme, themeId } = useRottaTheme();
    restoreTheme();
    expect(themeId.value).toBe('argila');
    loadSavedTheme('salvia');
    expect(themeId.value).toBe('salvia');
    expect(LocalStorage.get('rotta_theme')).toBe('salvia');
    expect(updateUISettings).not.toHaveBeenCalled();
  });

  const sideColor = () =>
    document
      .getElementById('rotta-custom-theme')
      ?.textContent.match(/--rotta-side-bg: (#\w+);/)[1];

  it('starts the custom combination from the colours on screen', () => {
    const { pickTheme, theme, customColors } = useRottaTheme();
    pickTheme('salvia');
    pickTheme('personalizada');
    expect(root.dataset.rottaTheme).toBe('personalizada');
    expect(theme.value.name).toBe('Personalizada');
    expect(customColors.value).toEqual(CUSTOM_STARTS.salvia);
    expect(sideColor()).toBe('#d3ddcc');
    expect(updateUISettings).toHaveBeenLastCalledWith({
      rotta_theme: 'personalizada',
      rotta_custom_colors: CUSTOM_STARTS.salvia,
    });
  });

  it('changes one part at a time and remembers it', () => {
    const { pickTheme, pickColor, theme, customColors } = useRottaTheme();
    pickTheme('personalizada');
    pickColor('side', 'mata');
    expect(theme.value.darkSidebar).toBe(true);
    pickColor('out', 'ceu');
    expect(customColors.value).toMatchObject({ side: 'mata', out: 'ceu' });
    expect(LocalStorage.get('rotta_custom_colors')).toEqual(customColors.value);

    updateUISettings.mockClear();
    pickColor('out', 'ceu');
    expect(updateUISettings).not.toHaveBeenCalled();

    pickTheme('nevoa');
    pickTheme('personalizada');
    expect(customColors.value).toMatchObject({ side: 'mata', out: 'ceu' });
  });

  it('keeps both picks when the second comes before the page is repainted', () => {
    // A slow computer: the browser takes a while to run the change.
    const waiting = [];
    document.startViewTransition = change => {
      waiting.push(change);
      return { ready: Promise.resolve(), finished: new Promise(() => {}) };
    };
    const { pickTheme, pickColor, theme, customColors } = useRottaTheme();
    pickTheme('noite');
    waiting.splice(0).forEach(change => change());
    pickTheme('personalizada');
    pickColor('out', 'folha');
    pickColor('list', 'nevoa');
    const expected = { ...CUSTOM_STARTS.noite, out: 'folha', list: 'nevoa' };
    expect(customColors.value).toEqual(expected);
    expect(LocalStorage.get('rotta_custom_colors')).toEqual(expected);
    // Nothing on the page changes before its turn.
    expect(theme.value.id).toBe('noite');

    waiting.splice(0).forEach(change => change());
    expect(theme.value.light.out).toBe('#B7DCC5');
    expect(sideColor()).toBe('#263442');
  });

  it('brings the custom colours back on reload and at sign in', () => {
    LocalStorage.set('rotta_custom_colors', { side: 'nevoa' });
    LocalStorage.set('rotta_theme', 'personalizada');
    const { restoreTheme, loadSavedTheme, customColors } = useRottaTheme();
    restoreTheme();
    expect(sideColor()).toBe('#d3dde7');

    loadSavedTheme('personalizada', { side: 'argila', out: 'inexistente' });
    expect(sideColor()).toBe('#e5d0c7');
    expect(customColors.value.out).toBe('musgo');

    // Someone else signs in on the same browser.
    loadSavedTheme('linho', undefined);
    expect(LocalStorage.get('rotta_custom_colors')).toBeNull();
    expect(updateUISettings).not.toHaveBeenCalled();
  });

  it('follows a custom colour picked in another tab', () => {
    const { followOtherTabs, customColors, themeId } = useRottaTheme();
    const stop = followOtherTabs();
    const change = key =>
      window.dispatchEvent(new StorageEvent('storage', { key }));
    LocalStorage.set('rotta_custom_colors', CUSTOM_STARTS.argila);
    change('rotta_custom_colors');
    expect(themeId.value).toBe('atual');
    LocalStorage.set('rotta_theme', 'personalizada');
    change('rotta_theme');
    expect(sideColor()).toBe('#e5d0c7');

    LocalStorage.set('rotta_custom_colors', {
      ...CUSTOM_STARTS.argila,
      side: 'pedra',
    });
    change('rotta_custom_colors');
    expect(customColors.value.side).toBe('pedra');
    expect(sideColor()).not.toBe('#e5d0c7');
    expect(updateUISettings).not.toHaveBeenCalled();
    stop();
  });

  it('falls back to the default when the saved name is unknown', () => {
    const { loadSavedTheme, themeId } = useRottaTheme();
    loadSavedTheme('nevoa');
    loadSavedTheme('cor-que-nao-existe');
    expect(themeId.value).toBe('atual');
    loadSavedTheme(undefined);
    expect(root.dataset.rottaTheme).toBeUndefined();
  });

  it('fades the page with a view transition when the browser has it', async () => {
    let finish;
    document.startViewTransition = vi.fn(change => {
      const done = change();
      return {
        ready: Promise.reject(new Error('skipped')),
        finished: new Promise(resolve => {
          finish = () => done.then(resolve);
        }),
      };
    });
    const { pickTheme } = useRottaTheme();
    pickTheme('linho');
    expect(document.startViewTransition).toHaveBeenCalledOnce();
    expect(root.dataset.rottaTheme).toBe('linho');
    expect(root.classList.contains('rotta-theme-fade')).toBe(true);
    finish();
    await new Promise(resolve => {
      setTimeout(resolve, 0);
    });
    expect(root.classList.contains('rotta-theme-fade')).toBe(false);
  });

  it('fades colour by colour in browsers without view transitions', () => {
    vi.useFakeTimers();
    useRottaTheme().pickTheme('noite');
    expect(root.classList.contains('rotta-theme-soft')).toBe(true);
    vi.advanceTimersByTime(800);
    expect(root.classList.contains('rotta-theme-soft')).toBe(false);
    vi.useRealTimers();
  });

  it('switches between light and dark', () => {
    const { pickScheme, readScheme, scheme, isDark } = useRottaTheme();
    readScheme();
    expect(scheme.value).toBe('auto');
    pickScheme('dark');
    expect(document.body.classList.contains('dark')).toBe(true);
    expect(isDark.value).toBe(true);
    pickScheme('light');
    expect(document.body.classList.contains('dark')).toBe(false);
    expect(scheme.value).toBe('light');
  });

  it('has the current colours first and the five combinations after', () => {
    expect(ROTTA_THEMES.map(theme => theme.id)).toEqual([
      'atual',
      'linho',
      'salvia',
      'nevoa',
      'noite',
      'argila',
    ]);
    const names = Object.keys(ROTTA_THEMES[0].light).sort();
    ROTTA_THEMES.forEach(theme => {
      expect(Object.keys(theme.light).sort()).toEqual(names);
      expect(Object.keys(theme.dark).sort()).toEqual(names);
    });
  });
});
