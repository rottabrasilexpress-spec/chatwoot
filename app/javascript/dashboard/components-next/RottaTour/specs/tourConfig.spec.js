import { isRottaTourActive, RTOUR_EXPIRES_AT, RTOUR_KEY } from '../tourConfig';

describe('isRottaTourActive', () => {
  const before = RTOUR_EXPIRES_AT - 1000;
  it('mostra antes do prazo para quem não concluiu', () => {
    expect(isRottaTourActive({}, before)).toBe(true);
    expect(isRottaTourActive(undefined, before)).toBe(true);
  });
  it('não mostra para quem já concluiu', () => {
    expect(isRottaTourActive({ [RTOUR_KEY]: true }, before)).toBe(false);
  });
  it('não mostra depois do prazo', () => {
    expect(isRottaTourActive({}, RTOUR_EXPIRES_AT + 1)).toBe(false);
  });
});
