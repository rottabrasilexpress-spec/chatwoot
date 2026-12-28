import { formatMoney, parseMoney } from './driverGroup';
import { shortPlace } from './rottaRoute';
import { isValidPickupDate, todayInBrazil } from './rottaPickup';

// The freight offered to a driver, as a WhatsApp text. It never says who the
// client is, what the client pays nor the number of the house.
const DAY = 86400000;
const MONTHS =
  'janeiro|fevereiro|mar[çc]o|abril|maio|junho|julho|agosto|setembro|outubro|novembro|dezembro';
const MONTH_LIST = [
  'jan',
  'fev',
  'mar',
  'abr',
  'mai',
  'jun',
  'jul',
  'ago',
  'set',
  'out',
  'nov',
  'dez',
];
const time = day => Date.parse(`${day}T00:00:00Z`);
const daysApart = (from, to) => Math.round((time(to) - time(from)) / DAY);

// ---------- Address without the number ----------
const STREET_KIND =
  /^(?:r|rua|av|avenida|trav|travessa|tv|alameda|al|estrada|est|rodovia|rod|pra[çc]a|largo|via|servid[ãa]o|br|sp|mg|pr|sc|rs|rj|ba|go|vila|jardim|jd|setor|parque|bairro|conjunto|loteamento|residencial)\.?$/i;
const COMPLEMENT =
  /(^|[\s,(-])(?:(?:apto|apt|ap|apartamento|bloco|bl|casa|cs|sala|sl|torre|andar|unidade|unid|lote|lt|quadra|qd|kitnet|km)(?:\b|(?=\d))\.?\s*:?\s*(?:n[º°o.]*\s*)?(?:\d[\w/-]*|[a-z](?![\p{L}\d]))|(?:fundos|sobreloja)(?!\p{L}))/giu;

const clean = value => String(value || '').trim();

export const addressWithoutNumber = value => {
  const text = clean(value)
    .replace(/\([^)]*\)/g, ' ')
    .replace(/\bcep\b[\s:.-]*[\d.\s-]*/gi, ' ')
    .replace(/\b\d{2}\.?\d{3}-?\d{3}\b/g, ' ')
    .replace(/\r?\n/g, ', ')
    .replace(
      /(^|,\s*)(?:rua|endere[çc]o)\s*:\s*(?=(?:rua|avenida|av)\b)/gi,
      '$1'
    )
    .replace(/(^|,\s*)rua\s*:\s*/gi, '$1Rua ')
    .replace(
      /(^|[,.]\s*)(?:bairro|cidade|estado|uf|endere[çc]o)\s*:\s*/gi,
      '$1'
    )
    .replace(COMPLEMENT, ', ')
    .replace(/\bs\s*\/\s*n\b[º°.]?/gi, ' ')
    .replace(
      /(?:^|[\s,])(?:n[úu]mero|num|n)\s*[º°o]?\s*[.:]?\s*\d[\w/-]*/gi,
      ' '
    )
    // "modelo200": the number glued to the name of the street.
    .replace(/(\p{L}{3,})\d+/gu, '$1');

  // Numbers that are part of a name stay: "Rua 7", "15 de Novembro".
  const month = new RegExp(`^\\s+de\\s+(?:${MONTHS})`, 'i');
  let kept = '';
  let last = 0;
  [...text.matchAll(/(?<![\p{L}\d])\d[\d./-]*[a-z]?(?![\p{L}\d])/giu)].forEach(
    match => {
      const before = text.slice(last, match.index);
      const previous = `${kept}${before}`.match(/([\p{L}.]+)\s+$/u)?.[1] || '';
      const after = text.slice(match.index + match[0].length);
      const named = STREET_KIND.test(previous) || month.test(after);
      kept += before + (named ? match[0] : '');
      last = match.index + match[0].length;
    }
  );
  return (
    `${kept}${text.slice(last)}`
      // A full stop ends a part, but not in "Av.", "Dr." or "Prof.".
      .split(/[,;]|(?<=\p{L}{5})\.\s+/u)
      .map(part =>
        part.replace(/\s{2,}/g, ' ').replace(/^[\s/.:ºª°-]+|[\s/.:ºª°-]+$/g, '')
      )
      .filter(part => /\p{L}{2}/u.test(part))
      .filter((part, index, all) => all.indexOf(part) === index)
      .join(', ')
  );
};

// ---------- Pickup dates ----------
const iso = (year, month, day) => {
  const value = `${year}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
  return isValidPickupDate(value) ? value : '';
};
const monthNumber = text => {
  if (!text) return 0;
  const digits = Number(text);
  if (digits) return digits;
  const name = text
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .slice(0, 3)
    .toLowerCase();
  return MONTH_LIST.indexOf(name) + 1;
};
// Without the year, the one that leaves the day closest to today.
const dayOf = (day, month, year, today) => {
  if (!day || !month) return '';
  if (year) return iso(year.length === 2 ? `20${year}` : year, month, day);
  const current = Number(today.slice(0, 4));
  return (
    [current - 1, current, current + 1]
      .map(option => iso(option, month, day))
      .filter(Boolean)
      .sort(
        (a, b) => Math.abs(daysApart(today, a)) - Math.abs(daysApart(today, b))
      )[0] || ''
  );
};
const DATE = `(\\d{1,2})(?!\\d)(?:\\s*[/.-]\\s*(\\d{1,2})(?!\\d)(?:\\s*[/.-]\\s*(\\d{4}|\\d{2})(?!\\d))?|\\s+de\\s+(${MONTHS}))?`;
const ONE = new RegExp(`(?<![\\d/])${DATE}`, 'i');
const RANGE = new RegExp(
  `(?<![\\d/])${DATE}\\s*(?:a|à|ao|at[ée]|e|ou|-|–)\\s*(?:o\\s+)?(?:dia\\s+)?${DATE}(?:\\s+de\\s+(\\d{4}))?`,
  'i'
);
const FLEXIBLE = new RegExp(
  `flexibilidade\\s+(?:at[ée]|para)\\s+(?:o\\s+)?(?:dia\\s+)?${DATE}`,
  'i'
);
const LONGEST_WINDOW = 45;

const rangeIn = (text, base, today) => {
  const match = clean(text).match(RANGE);
  if (!match) return null;
  const [, d1, m1, y1, name1, d2, m2, y2, name2, y3] = match;
  const monthB = monthNumber(m2 || name2);
  const monthA = monthNumber(m1 || name1);
  const baseMonth = base ? Number(base.slice(5, 7)) : 0;
  const year = y2 || y3 || (base && !monthB ? base.slice(0, 4) : '');
  const end = dayOf(d2, monthB || monthA || baseMonth, year || y1, today);
  const start = dayOf(d1, monthA || monthB || baseMonth, y1 || year, today);
  if (!start || !end) return null;
  // "28/12 a 04/01/2027": the year written belongs to the last day.
  const first =
    start > end && !y1
      ? iso(Number(end.slice(0, 4)) - 1, start.slice(5, 7), start.slice(8, 10))
      : start;
  const length = daysApart(first, end);
  if (length <= 0 || length > LONGEST_WINDOW) return null;
  return { start: first, end };
};

// The window as it is written, with the day of the pickup giving the month:
// { start, end }, or null when the text says no range.
export const windowSaid = (
  { collectionDate, collectionWindow },
  today = todayInBrazil()
) =>
  clean(collectionWindow)
    .split(/[;\n]|\.\s/)
    .map(part => rangeIn(part, collectionDate || '', today))
    .find(Boolean) || null;

// { start, end } of the pickup: the dates agreed in the chat first; before
// that, what the profile says. `end` equals `start` when there is one day only.
export const pickupWindow = (
  { schedule, moveDate, collectionWindow },
  today = todayInBrazil()
) => {
  const agreed = String(schedule?.starts_on || '').slice(0, 10);
  if (isValidPickupDate(agreed)) {
    const last = String(schedule.ends_on || '').slice(0, 10);
    return {
      start: agreed,
      end: isValidPickupDate(last) && last > agreed ? last : agreed,
    };
  }

  const typed = rangeIn(moveDate, '', today);
  if (typed) return typed;
  const one = clean(moveDate).match(ONE);
  const base = one
    ? dayOf(one[1], monthNumber(one[2] || one[4]), one[3], today)
    : '';
  // Only what is said about the pickup, never about the delivery.
  const said = clean(collectionWindow)
    .split(/[;\n]|\.\s/)
    .filter(
      part => !/entreg|sem flexib|coletad|n[ãa]o (?:pode|d[áa]|tem)/i.test(part)
    );
  const windows = said
    .map(part => {
      const range = rangeIn(part, base, today);
      if (range) return range;
      const until = part.match(FLEXIBLE);
      const end =
        until &&
        dayOf(
          until[1],
          monthNumber(until[2] || until[4]) || Number(base.slice(5, 7)),
          until[3] || base.slice(0, 4),
          today
        );
      return base && end && end > base ? { start: base, end } : null;
    })
    .filter(Boolean)
    .filter(({ start, end }) => !base || (base >= start && base <= end));
  if (windows.length) return windows[0];
  return base ? { start: base, end: base } : null;
};

const shortDay = (day, withYear) => {
  const [year, month, date] = day.split('-');
  return withYear ? `${date}/${month}/${year}` : `${date}/${month}`;
};
export const pickupText = (window, today = todayInBrazil()) => {
  if (!window) return 'a combinar';
  const { start, end } = window;
  const withYear = daysApart(today, end) > 300;
  if (end === start) return `dia ${shortDay(start, withYear)}`;
  return `a partir do dia ${shortDay(start, withYear)} até o dia ${shortDay(end, withYear)}`;
};

// ---------- Helpers ----------
const people = count => `${count} ajudante${count === 1 ? '' : 's'}`;
export const helpersLine = (origin, destination) =>
  [
    origin ? `${people(origin)} na coleta` : '',
    destination ? `${people(destination)} na entrega` : '',
  ]
    .filter(Boolean)
    .join(' e ');

// What is left to hire when the driver takes the place of one helper.
const hiring = count =>
  count === 1
    ? 'não precisa contratar ninguém'
    : `só contrata mais ${count - 1}`;
const helperHimself = (origin, destination) => {
  if (origin && destination && origin !== destination)
    return `na coleta ${hiring(origin)} e na entrega ${hiring(destination)}`;
  const count = origin || destination;
  if (origin && destination && count > 1)
    return `${hiring(count)} na coleta e mais ${count - 1} na entrega`;
  return hiring(count);
};
// The two prices the driver can choose from, always with what each one covers.
const twoOptions = (origin, destination, transport, withHelpers) => {
  const one = origin + destination === 1;
  const both = origin && destination ? ' na coleta e na entrega' : '';
  const place = `${one ? 'do' : 'de um'} ajudante${both}`;
  return [
    '*Você escolhe entre duas opções:*',
    `1️⃣ *Somente o transporte: ${transport}*\nLivre de carga e descarga. ${one ? 'O ajudante fica' : 'Os ajudantes ficam'} por nossa conta.`,
    `2️⃣ *Transporte mais ajudante${one ? '' : 's'}: ${withHelpers}*\n${[
      `A mudança precisa de ${helpersLine(origin, destination)}.`,
      one
        ? 'Esse valor já é o total, com o ajudante. Você mesmo contrata e paga ele.'
        : 'Esse valor já é o total, com os ajudantes. Você mesmo contrata e paga eles.',
      `Você também pode fazer a vez ${place}. Aí ${helperHimself(origin, destination)}.`,
    ].join(' ')}`,
  ].join('\n\n');
};

// ---------- The text ----------
export const itemLines = items =>
  clean(items)
    .split('\n')
    .map(line => line.replace(/^[\s•*-]+/, '').trim())
    .filter(Boolean)
    .map(line => `• ${line}`);

// A whole address typed where only the city goes still leaves without number.
const placeOf = value => {
  const place = shortPlace(value);
  return /\d/.test(place) ? addressWithoutNumber(place) : place;
};
const money = value => formatMoney(value).replace(/^R\$\s*/, 'R$ ');
const volume = m3 =>
  `${Number(m3).toLocaleString('pt-BR', { maximumFractionDigits: 2 })} m³`;

export const driverOfferText = ({
  origin,
  destination,
  originAddress,
  destinationAddress,
  window,
  value,
  // The whole price when the driver also takes care of the helpers.
  valueWithHelpers,
  cubage,
  items,
  helpersOrigin = 0,
  helpersDestination = 0,
  showAddresses = false,
  offerHelpers = false,
  transportOnly = false,
  today = todayInBrazil(),
}) => {
  const from = placeOf(origin);
  const to = placeOf(destination);
  const between = [from && `de *${from}*`, to && `para *${to}*`]
    .filter(Boolean)
    .join(' ');
  const price = typed => {
    const amount = parseMoney(typed);
    return amount ? money(amount) : 'a combinar';
  };
  const list = itemLines(items);
  const helpers = helpersOrigin + helpersDestination > 0;
  const choice = helpers && offerHelpers && !transportOnly;

  const facts = [
    `🗓️ *Coleta:* ${pickupText(window, today)}`,
    choice ? '' : `💰 *Valor:* ${price(value)}`,
    cubage ? `📦 *Cubagem estimada:* ${volume(cubage)}` : '',
  ].filter(Boolean);
  const places = showAddresses
    ? [
        ['🟢 *Endereço da coleta:*', originAddress, from],
        ['🔴 *Endereço da entrega:*', destinationAddress, to],
      ]
        .map(([label, address, city]) => {
          const street = addressWithoutNumber(address);
          return street || city ? `${label} ${street || city}` : '';
        })
        .filter(Boolean)
    : [];
  let service = '';
  if (choice)
    service = twoOptions(
      helpersOrigin,
      helpersDestination,
      price(value),
      price(valueWithHelpers)
    );
  else if (transportOnly)
    service =
      'É somente o transporte, livre de carga e descarga. Você não precisa carregar nem descarregar nada.';
  else if (helpers)
    service = `👷 Vai ter ${helpersLine(helpersOrigin, helpersDestination)}, por nossa conta.`;

  return [
    'Fala, meu amigo! Tudo certinho?',
    `Tenho um frete disponível. É uma mudança simples${between ? `, ${between}` : ''}.`,
    facts.join('\n'),
    places.join('\n'),
    service,
    list.length ? `*Lista de itens:*\n${list.join('\n')}` : '',
    'Tem interesse? Me avisa por aqui que a gente já combina.',
  ]
    .filter(Boolean)
    .join('\n\n');
};
