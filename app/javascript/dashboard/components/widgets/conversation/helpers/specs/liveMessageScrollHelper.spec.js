import {
  getLiveMessageAction,
  holdReadingPlace,
  isNearBottom,
  watchMessagePanelSize,
} from '../liveMessageScrollHelper';

describe('live message scroll helper', () => {
  it('detects when the message panel is close enough to its end', () => {
    expect(
      isNearBottom({ scrollHeight: 1000, scrollTop: 820, clientHeight: 120 })
    ).toBe(true);
    expect(
      isNearBottom({ scrollHeight: 1000, scrollTop: 500, clientHeight: 120 })
    ).toBe(false);
  });

  it('scrolls automatically when a live message arrives at the end', () => {
    expect(
      getLiveMessageAction({
        newLength: 11,
        oldLength: 10,
        isLoadingPrevious: false,
        wasNearBottom: true,
      })
    ).toEqual({ type: 'scroll' });
  });

  it('notifies without moving the viewport when the operator reads history', () => {
    expect(
      getLiveMessageAction({
        newLength: 13,
        oldLength: 10,
        isLoadingPrevious: false,
        wasNearBottom: false,
      })
    ).toEqual({ type: 'notify', addedMessages: 3 });
  });

  it('ignores pagination and non-growing message collections', () => {
    expect(
      getLiveMessageAction({
        newLength: 12,
        oldLength: 10,
        isLoadingPrevious: true,
        wasNearBottom: false,
      })
    ).toEqual({ type: 'ignore' });
    expect(
      getLiveMessageAction({
        newLength: 10,
        oldLength: 10,
        isLoadingPrevious: false,
        wasNearBottom: true,
      })
    ).toEqual({ type: 'ignore' });
  });
});

describe('watchMessagePanelSize', () => {
  let observers;
  let panel;
  const addDay = () => panel.appendChild(document.createElement('li'));

  beforeEach(() => {
    observers = [];
    vi.stubGlobal(
      'ResizeObserver',
      class {
        constructor(callback) {
          this.callback = callback;
          this.targets = new Set();
          observers.push(this);
        }

        observe(target) {
          this.targets.add(target);
        }

        unobserve(target) {
          this.targets.delete(target);
        }

        disconnect() {
          this.targets.clear();
        }
      }
    );
    panel = document.createElement('ul');
    Array.from({ length: 6 }, addDay);
  });
  afterEach(() => vi.unstubAllGlobals());

  it('follows the panel and the end of the conversation, not the whole history', async () => {
    const onResize = vi.fn();
    const stop = watchMessagePanelSize(panel, onResize);
    const [sizes] = observers;
    const lastDays = () => [...panel.children].slice(-3);
    expect([...sizes.targets]).toEqual([panel, ...lastDays()]);
    sizes.callback();
    expect(onResize).toHaveBeenCalledOnce();

    addDay();
    await Promise.resolve();
    expect(new Set(sizes.targets)).toEqual(new Set([panel, ...lastDays()]));

    stop();
    expect(sizes.targets.size).toBe(0);
  });
});

describe('holdReadingPlace', () => {
  const setup = () => {
    document.body.innerHTML = '<ul><li id="message30"></li></ul>';
    const panel = document.querySelector('ul');
    panel.scrollTop = 120;
    const place = { top: -50 };
    panel.firstChild.getBoundingClientRect = () => place;
    return { panel, place };
  };

  it('keeps what is being read in the same spot', () => {
    const { panel, place } = setup();
    const putBack = holdReadingPlace(panel, [{ id: 10 }, { id: 30 }]);
    place.top = 750;
    putBack();
    expect(panel.scrollTop).toBe(920);
  });

  it('does not touch the scroll when the browser kept the place', () => {
    const { panel } = setup();
    holdReadingPlace(panel, [{ id: 30 }])();
    expect(panel.scrollTop).toBe(120);
  });

  it('ignores messages of the conversation that was just closed', () => {
    const { panel, place } = setup();
    const putBack = holdReadingPlace(panel, [{ id: 99 }]);
    place.top = 750;
    putBack();
    expect(panel.scrollTop).toBe(120);
  });
});
