import { teamWindow } from 'dashboard/helper/rottaTeam';
import {
  canSkipNews,
  LAST_RELEASE,
  NEWS_KEY,
  RELEASES,
  hasNews,
  isDeveloper,
  pendingReleases,
  savedStep,
  saveStep,
} from './newsConfig';
import {
  arrowPaths,
  frameOf,
  placeCard,
  placeStage,
  ringPath,
  veilPath,
} from './newsTargets';
import { stepsOf } from './release';
import { dayName, KINDS, RELEASE_INFO } from './releaseInfo';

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

  it('opens the example beside the card, or above it on a small screen', () => {
    [view, { width: 1024, height: 768 }].forEach(size => {
      const stage = { ...placeStage('window', card, size), kind: 'window' };
      const place = placeCard(null, card, size, stage);
      expect(inside(place, size)).toBe(true);
      expect(place.left).toBeGreaterThan(stage.left + stage.width);
      const near = frameOf(
        rect(stage.left + 40, stage.top + 80, 300, 90),
        size
      );
      expect(placeCard(near, card, size, stage).arrow.to).toBe('left');
    });
    const phone = { width: 390, height: 844 };
    const top = { ...placeStage('window', { width: 366, height: 260 }, phone) };
    const below = placeCard(null, { width: 366, height: 260 }, phone, top);
    expect(below.top).toBeGreaterThan(top.top + top.height);
  });

  it('draws the hole, the circle and the arrow with real numbers', () => {
    const near = frameOf(rect(200, 200, 120, 40), view);
    const shapes = [
      veilPath(null, view),
      veilPath(near, view),
      ringPath(near),
      ringPath(frameOf(rect(100, 100, 600, 300), view)),
      ...Object.values(
        arrowPaths({ tail: { x: 10, y: 10 }, tip: { x: 90, y: 50 } })
      ),
    ];
    shapes.forEach(path => expect(path).not.toMatch(/NaN|undefined|Infinity/));
    // The same commands, so the browser slides the hole between two targets.
    const commands = path => path.replace(/[^A-Z]/gi, '');
    expect(commands(shapes[0])).toBe(commands(shapes[1]));
  });

  it('shows every update on the screen, from the visual tour on', () => {
    RELEASES.filter(id => id >= '2026-12-25d').forEach(id =>
      expect(stepsOf([id]).some(({ target, demo }) => target || demo)).toBe(
        true
      )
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

describe('Novidades', () => {
  it('has a line and steps for every update', () => {
    RELEASES.forEach(id => {
      const info = RELEASE_INFO[id];
      expect(Object.keys(KINDS)).toContain(info?.kind);
      expect(info.title.length).toBeLessThan(45);
      expect(info.text).toMatch(/\.$/);
      expect(stepsOf([id]).length).toBeGreaterThan(0);
    });
  });

  it('names the days the way people say them', () => {
    const now = new Date('2026-12-25T01:30:00Z');
    expect(dayName('2026-12-24h-novidades', now)).toBe('Hoje, 24 de dezembro');
    expect(dayName('2026-12-23-calendario', now)).toBe('Ontem, 23 de dezembro');
    expect(dayName('2026-12-20-x', now)).toBe('20 de dezembro');
  });

  it('lets only the developer say it was already seen', () => {
    expect(isDeveloper({ id: 1 })).toBe(true);
    expect(isDeveloper({ id: 2 })).toBe(false);
    expect(isDeveloper(undefined)).toBe(false);
  });

  it('lets who the master chose skip it too', () => {
    expect(canSkipNews({ id: 1 })).toBe(true);
    expect(canSkipNews({ id: 2 })).toBe(false);
    teamWindow.skipNews = true;
    expect(canSkipNews({ id: 2 })).toBe(true);
    teamWindow.skipNews = false;
  });
});
