import { installMobileTapGuard, keepInsideScreen } from '../mobileTapGuard';

const rect = (left, top, width, height) => ({
  left,
  top,
  width,
  height,
  right: left + width,
  bottom: top + height,
  x: left,
  y: top,
});

const place = (el, box) => {
  el.getBoundingClientRect = () => box;
  return el;
};

describe('mobileTapGuard', () => {
  let popup;
  let card;
  let opened;

  beforeAll(() => {
    window.matchMedia = query => ({ matches: query.includes('max-width') });
    Object.defineProperty(window, 'innerWidth', { value: 390 });
    Object.defineProperty(window, 'innerHeight', { value: 844 });
    installMobileTapGuard(window);
  });

  beforeEach(() => {
    vi.useFakeTimers();
    document.body.innerHTML = '';
    opened = vi.fn();
    card = place(document.createElement('button'), rect(0, 400, 390, 70));
    card.addEventListener('click', opened);
    popup = place(document.createElement('div'), rect(10, 70, 196, 303));
    popup.style.position = 'absolute';
    popup.style.zIndex = '50';
    document.body.append(card, popup);
  });

  afterEach(() => vi.useRealTimers());

  const tap = target => {
    target.dispatchEvent(new Event('pointerdown', { bubbles: true }));
    target.dispatchEvent(new MouseEvent('click', { bubbles: true }));
  };

  it('closes the open menu without opening the conversation underneath', () => {
    // The menu closes itself on the outside click, as the real menus do.
    const close = () => popup.remove();
    window.addEventListener('click', close, true);

    tap(card);
    vi.advanceTimersByTime(200);

    expect(popup.isConnected).toBe(false);
    expect(opened).not.toHaveBeenCalled();
    window.removeEventListener('click', close, true);
  });

  it('lets the tap through when the pop-up stays open by design', () => {
    tap(card);
    expect(opened).not.toHaveBeenCalled();

    vi.advanceTimersByTime(200);

    expect(opened).toHaveBeenCalledOnce();
  });

  it('does not touch taps when nothing is open or the tap is inside the menu', () => {
    const item = place(
      document.createElement('button'),
      rect(20, 100, 150, 30)
    );
    const picked = vi.fn();
    item.addEventListener('click', picked);
    popup.append(item);

    tap(item);
    expect(picked).toHaveBeenCalledOnce();

    popup.remove();
    tap(card);
    expect(opened).toHaveBeenCalledOnce();
  });

  it('pulls a menu that opened past the screen edge back inside', () => {
    const menu = place(document.createElement('div'), rect(-209, 67, 338, 163));
    document.body.append(menu);

    keepInsideScreen(menu, window);

    expect(menu.style.translate).toBe('217px 0');
  });
});
