import { effectScope } from 'vue';
import { useFloatingWindow } from '../useFloatingWindow';

const pointer = (type, x, y) => {
  const event = new Event(type, { cancelable: true });
  Object.assign(event, { clientX: x, clientY: y, button: 0 });
  return event;
};
const pick = ({ windowStyle }) => {
  const { left, top, width, height } = windowStyle.value;
  return [left, top, width, height].map(parseFloat);
};

describe('useFloatingWindow', () => {
  const scopes = [];
  const start = (options = {}) => {
    const scope = effectScope();
    scopes.push(scope);
    return scope.run(() =>
      useFloatingWindow({
        width: 900,
        height: 600,
        minWidth: 440,
        minHeight: 380,
        ...options,
      })
    );
  };
  const drag = (win, edge, dx, dy) => {
    const down = pointer('pointerdown', 500, 300);
    Object.defineProperty(down, 'target', { value: { closest: () => null } });
    win.startGesture(edge, down);
    window.dispatchEvent(pointer('pointermove', 500 + dx, 300 + dy));
    window.dispatchEvent(pointer('pointerup', 500 + dx, 300 + dy));
  };
  beforeEach(() => {
    window.innerWidth = 1360;
    window.innerHeight = 860;
  });
  afterEach(() => scopes.splice(0).forEach(scope => scope.stop()));

  it('opens in the middle and follows the pointer', () => {
    const win = start();
    expect(pick(win)).toEqual([230, 130, 900, 600]);
    drag(win, 'move', 100, 50);
    expect(pick(win)).toEqual([330, 180, 900, 600]);
  });

  it('always leaves the title bar within reach', () => {
    const win = start();
    drag(win, 'move', 5000, 5000);
    expect(pick(win).slice(0, 2)).toEqual([1220, 804]);
    drag(win, 'move', -9000, -9000);
    expect(pick(win).slice(0, 2)).toEqual([-760, 12]);
  });

  it('resizes by a corner without going below the minimum', () => {
    const win = start();
    drag(win, 'se', -300, -100);
    expect(pick(win)).toEqual([230, 130, 600, 500]);
    drag(win, 'nw', 900, 900);
    expect(pick(win)).toEqual([390, 250, 440, 380]);
  });

  it('follows its content until somebody moves it', () => {
    const win = start();
    win.fitHeight(500);
    expect(pick(win)).toEqual([230, 180, 900, 500]);
    // A longer content keeps room to be dragged up and down.
    win.fitHeight(4000);
    expect(pick(win)[3]).toBe(796);
    drag(win, 'move', 0, 10);
    win.fitHeight(400);
    expect(pick(win)[3]).toBe(796);
  });

  it('fills the screen when maximised and comes back', () => {
    const win = start();
    win.toggleMaximize();
    expect(win.filled.value).toBe(true);
    expect(win.windowStyle.value.left).toBeUndefined();
    win.toggleMaximize();
    expect(pick(win)).toEqual([230, 130, 900, 600]);
  });

  it('brings the last window touched to the front', () => {
    const first = start();
    const second = start();
    const z = win => win.windowStyle.value.zIndex;
    expect(z(second)).toBeGreaterThan(z(first));
    first.bringToFront();
    expect(z(first)).toBeGreaterThan(z(second));
  });
});
