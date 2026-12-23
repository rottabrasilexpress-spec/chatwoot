import { useRottaTheme } from '../useRottaTheme';
import { useUISettings } from 'dashboard/composables/useUISettings';
import { LocalStorage } from 'shared/helpers/localStorage';
import { ROTTA_THEMES } from 'dashboard/helper/rottaThemes';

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
