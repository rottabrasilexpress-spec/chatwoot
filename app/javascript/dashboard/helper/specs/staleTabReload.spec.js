import { reloadStaleTab } from '../staleTabReload';

const missing = new TypeError(
  'Failed to fetch dynamically imported module: /vite/assets/Index-old.js'
);
const to = { fullPath: '/app/accounts/1/calendario' };

describe('reloadStaleTab', () => {
  let fail;
  let assign;

  beforeEach(() => {
    vi.useFakeTimers();
    window.sessionStorage.clear();
    assign = vi.fn();
    vi.stubGlobal('location', { assign });
    reloadStaleTab({
      onError: handler => {
        fail = handler;
      },
    });
  });

  afterEach(() => {
    vi.useRealTimers();
    vi.unstubAllGlobals();
  });

  it('opens the wanted screen again after the draft is saved', () => {
    fail(missing, to);
    expect(assign).not.toHaveBeenCalled();
    vi.runAllTimers();
    expect(assign).toHaveBeenCalledExactlyOnceWith(to.fullPath);
  });

  it('does not loop when the file keeps failing', () => {
    fail(missing, to);
    fail(missing, to);
    vi.runAllTimers();
    expect(assign).toHaveBeenCalledTimes(1);
  });

  it('leaves other errors and a lost connection alone', () => {
    fail(new Error('Cannot read properties of undefined'), to);
    vi.stubGlobal('navigator', { onLine: false });
    fail(missing, to);
    vi.runAllTimers();
    expect(assign).not.toHaveBeenCalled();
  });
});
