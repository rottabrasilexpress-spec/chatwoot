import { whenTabVisible } from '../whenTabVisible';

const setHidden = hidden => {
  Object.defineProperty(document, 'hidden', {
    configurable: true,
    get: () => hidden,
  });
  document.dispatchEvent(new Event('visibilitychange'));
};

describe('whenTabVisible', () => {
  afterEach(() => {
    setHidden(false);
    delete document.hidden;
  });

  it('runs at once while the tab is visible', () => {
    const task = vi.fn();
    whenTabVisible('counts', task);
    expect(task).toHaveBeenCalledTimes(1);
  });

  it('runs only the last task of each key when the tab is shown again', () => {
    setHidden(true);
    const old = vi.fn();
    const last = vi.fn();
    const other = vi.fn();
    whenTabVisible('counts', old);
    whenTabVisible('counts', last);
    whenTabVisible('labels', other);
    expect(last).not.toHaveBeenCalled();

    setHidden(false);
    setHidden(false);

    expect(old).not.toHaveBeenCalled();
    expect(last).toHaveBeenCalledTimes(1);
    expect(other).toHaveBeenCalledTimes(1);
  });
});
