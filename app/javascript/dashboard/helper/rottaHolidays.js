// The days the country stops, for the calendar. National holidays come from the
// law; "ponto facultativo" are the days most offices and buildings close too.
// State and city holidays are not here.
const NATIONAL = {
  '01-01': 'Ano Novo',
  '04-21': 'Tiradentes',
  '05-01': 'Dia do Trabalho',
  '09-07': 'Independência',
  '10-12': 'Aparecida',
  '11-02': 'Finados',
  '11-15': 'República',
  '11-20': 'Consciência Negra',
  '12-25': 'Natal',
};
const OPTIONAL = {
  '12-24': 'Véspera de Natal',
  '12-31': 'Véspera de Ano Novo',
};
// For the narrow days of the month.
const SHORT = {
  'Véspera de Natal': 'Véspera',
  'Véspera de Ano Novo': 'Véspera',
  'Dia do Trabalho': 'Trabalho',
  'Consciência Negra': 'Consciência',
  'Quarta de Cinzas': 'Cinzas',
  'Sexta-feira Santa': 'Sexta Santa',
};
const DAY_MS = 86400000;

// Easter Sunday (Meeus), in days since 1970.
const easter = year => {
  const a = year % 19;
  const b = Math.floor(year / 100);
  const c = year % 100;
  const d = Math.floor((b + 8) / 25);
  const e = Math.floor((b - d + 1) / 3);
  const f = (19 * a + b - Math.floor(b / 4) - e + 15) % 30;
  const g = (32 + 2 * (b % 4) + 2 * Math.floor(c / 4) - f - (c % 4)) % 7;
  const h = Math.floor((a + 11 * f + 22 * g) / 451);
  const sum = f + g - 7 * h + 114;
  return Date.UTC(year, Math.floor(sum / 31) - 1, (sum % 31) + 1) / DAY_MS;
};
// Days from Easter.
const MOVABLE = {
  [-48]: { name: 'Carnaval' },
  [-47]: { name: 'Carnaval' },
  [-46]: { name: 'Quarta de Cinzas' },
  [-2]: { name: 'Sexta-feira Santa', national: true },
  0: { name: 'Páscoa' },
  60: { name: 'Corpus Christi' },
};
const easters = {};

// { name, national } or null, for a day like "2026-12-25".
export const holidayOf = day => {
  const text = String(day || '');
  const date = text.slice(5);
  if (NATIONAL[date]) return { name: NATIONAL[date], national: true };
  if (OPTIONAL[date]) return { name: OPTIONAL[date], national: false };
  const year = Number(text.slice(0, 4));
  if (!year) return null;
  easters[year] ??= easter(year);
  const found =
    MOVABLE[Date.parse(`${text}T00:00:00Z`) / DAY_MS - easters[year]];
  return found ? { national: false, ...found } : null;
};
export const holidayShort = ({ name }) => SHORT[name] || name;
export const holidayText = ({ name, national }) => {
  if (name === 'Páscoa') return 'Domingo de Páscoa';
  return `${name}, ${national ? 'feriado nacional' : 'ponto facultativo'}`;
};
