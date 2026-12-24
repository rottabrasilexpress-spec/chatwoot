import {
  LAST_RELEASE,
  NEWS_KEY,
  RELEASES,
  hasNews,
  pendingReleases,
  savedStep,
  saveStep,
} from './newsConfig';
import { frameOf, placeCard } from './newsTargets';
import { stepsOf } from './release';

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
    expect(hasNews({ [NEWS_KEY]: LAST_RELEASE })).toBe(false);
    expect(hasNews({ [NEWS_KEY]: '2026-01-01-antiga' })).toBe(true);
  });

  it('shows every update the person missed, the oldest first', () => {
    expect([...RELEASES].sort()).toEqual(RELEASES);
    expect(pendingReleases({})).toEqual(RELEASES);
    expect(pendingReleases({ [NEWS_KEY]: RELEASES[0] })).toEqual(
      RELEASES.slice(1)
    );
    const all = stepsOf(RELEASES).map(({ title }) => title);
    expect(all[0]).toBe(stepsOf([RELEASES[0]])[0].title);
    expect(all).toEqual(
      expect.arrayContaining(stepsOf([LAST_RELEASE]).map(({ title }) => title))
    );
  });

  it('goes on from the same step after a refresh', () => {
    expect(savedStep('a', 12)).toBe(0);
    saveStep('a', 4);
    expect(savedStep('a', 12)).toBe(4);
    // Fewer steps than before, or another update: from the beginning.
    expect(savedStep('a', 3)).toBe(0);
    expect(savedStep('b', 12)).toBe(0);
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
    RELEASES.forEach(id => expect(stepsOf([id]).length).toBeGreaterThan(0));
    stepsOf(RELEASES).forEach(({ title, body, list, target, icon }) => {
      expect(title).toBeTruthy();
      expect(Boolean(body || list?.length)).toBe(true);
      expect(Boolean(target || icon)).toBe(true);
    });
  });
});
