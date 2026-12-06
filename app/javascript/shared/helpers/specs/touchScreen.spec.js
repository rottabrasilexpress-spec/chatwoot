import { isTouchScreen } from '../touchScreen';

const windowWith = matches => ({
  matchMedia: query => ({
    matches: query === '(hover: none) and (pointer: coarse)' && matches,
  }),
});

describe('isTouchScreen', () => {
  it('is true on a phone, where nothing hovers and the pointer is a finger', () => {
    expect(isTouchScreen(windowWith(true))).toBe(true);
  });

  it('is false with a mouse, even on a narrow window', () => {
    expect(isTouchScreen(windowWith(false))).toBe(false);
  });

  it('is false when the browser cannot answer media queries', () => {
    expect(isTouchScreen({})).toBe(false);
    expect(isTouchScreen(null)).toBe(false);
  });
});
