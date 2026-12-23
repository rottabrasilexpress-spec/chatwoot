import {
  NEWS_KEY,
  RELEASE_ID,
  hasNews,
  savedStep,
  saveStep,
} from './newsConfig';
import { frameOf, placeCard } from './newsTargets';
import { STEPS } from './release';

const view = { width: 1440, height: 900 };
const card = { width: 380, height: 240 };
const rect = (left, top, width, height) => ({
  left,
  top,
  right: left + width,
  bottom: top + height,
});
const inside = ({ left, top }, size = view) =>
  left >= 0 &&
  top >= 0 &&
  left + card.width <= size.width &&
  top + card.height <= size.height;

describe('RottaNews', () => {
  beforeEach(() => window.localStorage.clear());

  it('shows until this release is finished, and again on the next one', () => {
    expect(hasNews({})).toBe(true);
    expect(hasNews(undefined)).toBe(true);
    expect(hasNews({ [NEWS_KEY]: RELEASE_ID })).toBe(false);
    expect(hasNews({ [NEWS_KEY]: '2026-01-01-antiga' })).toBe(true);
  });

  it('goes on from the same step after a refresh', () => {
    expect(savedStep(12)).toBe(0);
    saveStep(4);
    expect(savedStep(12)).toBe(4);
    // Fewer steps than before, or another release: from the beginning.
    expect(savedStep(3)).toBe(0);
    window.localStorage.setItem('rotta_news_step', 'outra|4');
    expect(savedStep(12)).toBe(0);
  });

  it('keeps the card beside the target and inside the window', () => {
    const menu = placeCard(frameOf(rect(8, 72, 184, 32), view), card, view);
    expect(menu.arrow.to).toBe('left');
    const side = placeCard(
      frameOf(rect(1100, 200, 320, 300), view),
      card,
      view
    );
    expect(side.arrow.to).toBe('right');
    const top = placeCard(frameOf(rect(220, 20, 1200, 40), view), card, view);
    expect(top.arrow.to).toBe('up');
    const whole = placeCard(frameOf(rect(0, 0, 1440, 900), view), card, view);
    expect(whole.arrow).toBeUndefined();
    [menu, side, top, whole, placeCard(null, card, view)].forEach(place =>
      expect(inside(place)).toBe(true)
    );
  });

  it('has something to say on every step', () => {
    expect(STEPS.length).toBeGreaterThan(2);
    STEPS.forEach(({ title, body, list, target, icon }) => {
      expect(title).toBeTruthy();
      expect(Boolean(body || list?.length)).toBe(true);
      expect(Boolean(target || icon)).toBe(true);
    });
  });
});
