import { lazyScreens, preloadWhenIdle } from '../idlePreload';

describe('idlePreload', () => {
  beforeEach(() => {
    vi.useFakeTimers();
    vi.stubGlobal('requestIdleCallback', callback => setTimeout(callback, 1));
  });

  afterEach(() => {
    vi.useRealTimers();
    vi.unstubAllGlobals();
  });

  it('loads one at a time, once each, and goes on after a failure', async () => {
    const order = [];
    const first = vi.fn(async () => order.push('first'));
    const broken = vi.fn(async () => {
      order.push('broken');
      throw new Error('offline');
    });
    const last = vi.fn(async () => order.push('last'));

    preloadWhenIdle([first, broken, first, last]);
    expect(first).not.toHaveBeenCalled();
    await vi.runAllTimersAsync();

    expect(order).toEqual(['first', 'broken', 'last']);
  });

  it('loads nothing ahead when the browser saves data', async () => {
    vi.stubGlobal('navigator', { connection: { saveData: true } });
    const load = vi.fn(async () => {});

    preloadWhenIdle([load]);
    await vi.runAllTimersAsync();

    expect(load).not.toHaveBeenCalled();
  });

  it('lists the daily screens still to be fetched, and no other', () => {
    const calendar = () => Promise.resolve();
    const other = () => Promise.resolve();
    const router = {
      getRoutes: () => [
        { name: 'rotta_calendar', components: { default: calendar } },
        { name: 'search', components: { default: { name: 'Loaded' } } },
        { name: 'labels_list', components: { default: other } },
        { name: 'portals_articles_edit', components: { default: other } },
        { name: 'rotta_gmail', components: null },
      ],
    };
    expect(lazyScreens(router)).toEqual([calendar]);
  });
});
