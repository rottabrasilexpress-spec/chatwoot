import {
  batteryFill,
  creditAmount,
  creditLevel,
  lastsKey,
  readingTime,
  shortAmount,
} from '../openRouterCredits';

const credits = (remaining, daysLeft, level = 'good') => ({
  remaining,
  days_left: daysLeft,
  level,
});

describe('openRouterCredits', () => {
  it('writes the balance in dollars, never rounding the short one up', () => {
    expect(creditAmount(17.72).replace(/\s/g, ' ')).toBe('US$ 17,72');
    expect(creditAmount(1234.5).replace(/\s/g, ' ')).toBe('US$ 1.234,50');
    expect(shortAmount(17.99).replace(/\s/g, ' ')).toBe('$ 17');
  });

  it('takes the level from the server and adds empty and unknown', () => {
    expect(creditLevel(credits(17, 4, 'medium'))).toBe('medium');
    expect(creditLevel(credits(0, 0, 'low'))).toBe('empty');
    expect(creditLevel(null)).toBe('unknown');
  });

  it('fills the battery with two weeks of use', () => {
    expect(batteryFill(credits(100, 40))).toBe(1);
    expect(batteryFill(credits(20, 7))).toBe(0.5);
    expect(batteryFill(credits(0.1, 0.02))).toBe(0.08);
    expect(batteryFill(credits(0, 0))).toBe(0);
    expect(batteryFill(null)).toBe(0);
  });

  it('says how long it lasts', () => {
    expect(lastsKey(credits(1, 0.4))).toBe('LASTS_LESS');
    expect(lastsKey(credits(6, 1.9))).toBe('LASTS_ONE');
    expect(lastsKey(credits(17, 4.4))).toBe('LASTS');
    expect(lastsKey(credits(300, 31))).toBe('LASTS_LONG');
    expect(lastsKey(credits(0, 0))).toBeNull();
  });

  it('gives the day only when the reading is not from today', () => {
    const now = new Date(2026, 11, 23, 15, 30);
    expect(readingTime(new Date(2026, 11, 23, 15, 9), now)).toEqual({
      time: '15:09',
    });
    expect(readingTime(new Date(2026, 11, 22, 8, 5), now)).toEqual({
      time: '08:05',
      date: '22/12',
    });
  });
});
