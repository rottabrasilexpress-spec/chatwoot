import { holidayOf, holidayText } from '../rottaHolidays';

const name = day => holidayOf(day)?.name;

describe('rottaHolidays', () => {
  it('knows the national holidays by law', () => {
    expect(holidayOf('2026-12-25')).toEqual({ name: 'Natal', national: true });
    expect(name('2027-01-01')).toBe('Ano Novo');
    expect(name('2026-11-20')).toBe('Consciência Negra');
    expect(name('2027-09-07')).toBe('Independência');
    expect(holidayOf('2026-12-23')).toBeNull();
    expect(holidayOf('')).toBeNull();
  });

  it('finds the ones that follow Easter', () => {
    expect(name('2026-04-05')).toBe('Páscoa');
    expect(name('2027-03-28')).toBe('Páscoa');
    expect(name('2027-02-09')).toBe('Carnaval');
    expect(name('2027-02-08')).toBe('Carnaval');
    expect(name('2027-02-10')).toBe('Quarta de Cinzas');
    expect(holidayOf('2027-03-26')).toEqual({
      name: 'Sexta-feira Santa',
      national: true,
    });
    expect(name('2027-05-27')).toBe('Corpus Christi');
    expect(name('2028-04-16')).toBe('Páscoa');
  });

  it('says which days the country really stops', () => {
    expect(holidayText(holidayOf('2026-12-25'))).toBe(
      'Natal, feriado nacional'
    );
    expect(holidayText(holidayOf('2026-12-24'))).toBe(
      'Véspera de Natal, ponto facultativo'
    );
    expect(holidayText(holidayOf('2027-03-28'))).toBe('Domingo de Páscoa');
  });
});
