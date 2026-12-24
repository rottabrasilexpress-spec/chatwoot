import { daysBetween, freightMoment, longDay } from '../freightPass';

const at = (day, hour = 12) =>
  new Date(`${day}T${String(hour).padStart(2, '0')}:00:00`);
const freight = {
  status: 'active',
  collection_date: '2026-12-22',
  delivery_date: '2026-12-27',
};

describe('freightPass', () => {
  it('writes the day in words, on the right weekday', () => {
    expect(longDay('2026-12-22')).toBe('ter, 22 de dez');
    expect(longDay('2027-01-01')).toBe('sex, 1 de jan');
    expect(longDay('')).toBe('');
    expect(longDay('22/12/2026')).toBe('');
  });

  it('counts calendar days', () => {
    expect(daysBetween('2026-12-22', '2026-12-27')).toBe(5);
    expect(daysBetween('2026-12-31', '2027-01-01')).toBe(1);
    expect(daysBetween('2026-12-22', null)).toBeNull();
  });

  it.each([
    ['2026-12-19', 'Coleta em 3 dias', 'later'],
    ['2026-12-21', 'Coleta amanhã', 'soon'],
    ['2026-12-22', 'Coleta hoje', 'now'],
    ['2026-12-23', 'Entrega em 4 dias', 'later'],
    ['2026-12-26', 'Entrega amanhã', 'soon'],
    ['2026-12-27', 'Entrega hoje', 'now'],
  ])('on %s says "%s"', (day, text, tone) => {
    // Late at night it is still the same day.
    expect(freightMoment(freight, at(day, 23))).toEqual({ text, tone });
  });

  it('follows what the calendar already knows that happened', () => {
    const now = at('2026-12-22');
    expect(freightMoment(freight, now, { pickup: true }).text).toBe(
      'Entrega em 5 dias'
    );
    expect(freightMoment(freight, now, { delivery: true })).toEqual({
      text: 'Entregue',
      tone: 'done',
    });
  });

  it('says nothing after the delivery day, and knows a finished freight', () => {
    expect(freightMoment(freight, at('2026-12-28'))).toBeNull();
    expect(freightMoment({ ...freight, status: 'finished' }).text).toBe(
      'Concluído'
    );
    expect(freightMoment({}, at('2026-12-28'))).toBeNull();
  });
});
