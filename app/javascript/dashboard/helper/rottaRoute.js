import { pickupDateLabel, splitPickupName } from './rottaPickup';

// Route of a closed move, always abbreviated ("Joinville - SC"), read from the
// contact's move profile, where the text may be a city or a whole address.

const STATES = {
  AC: 'Acre',
  AL: 'Alagoas',
  AP: 'Amapá',
  AM: 'Amazonas',
  BA: 'Bahia',
  CE: 'Ceará',
  DF: 'Distrito Federal',
  ES: 'Espírito Santo',
  GO: 'Goiás',
  MA: 'Maranhão',
  MT: 'Mato Grosso',
  MS: 'Mato Grosso do Sul',
  MG: 'Minas Gerais',
  PA: 'Pará',
  PB: 'Paraíba',
  PR: 'Paraná',
  PE: 'Pernambuco',
  PI: 'Piauí',
  RJ: 'Rio de Janeiro',
  RN: 'Rio Grande do Norte',
  RS: 'Rio Grande do Sul',
  RO: 'Rondônia',
  RR: 'Roraima',
  SC: 'Santa Catarina',
  SP: 'São Paulo',
  SE: 'Sergipe',
  TO: 'Tocantins',
};

// Last CEP prefix (three digits) of each state's range, in order.
const CEP_RANGES = [
  [199, 'SP'],
  [289, 'RJ'],
  [299, 'ES'],
  [399, 'MG'],
  [489, 'BA'],
  [499, 'SE'],
  [569, 'PE'],
  [579, 'AL'],
  [589, 'PB'],
  [599, 'RN'],
  [639, 'CE'],
  [649, 'PI'],
  [659, 'MA'],
  [688, 'PA'],
  [689, 'AP'],
  [692, 'AM'],
  [693, 'RR'],
  [698, 'AM'],
  [699, 'AC'],
  [727, 'DF'],
  [729, 'GO'],
  [736, 'DF'],
  [767, 'GO'],
  [769, 'RO'],
  [779, 'TO'],
  [788, 'MT'],
  [789, 'RO'],
  [799, 'MS'],
  [879, 'PR'],
  [899, 'SC'],
  [999, 'RS'],
];

const UF = Object.keys(STATES).join('|');
const CEP = /(?:\bcep\b\s*:?\s*)?\b(\d{2})\.?(\d{3})\s*-?\s*\d{3}\b/i;
// "/SC", "- SC", "(SC)" in any case, or a bare "SC" in capitals or at the end.
const UF_AFTER_SEPARATOR = new RegExp(
  `[,/(–-]\\s*(${UF})(?=$|[\\s,.;)/–-])`,
  'gi'
);
const UF_CAPITALS = new RegExp(`(?:^|\\s)(${UF})(?=$|[\\s,.;)/–-])`, 'g');
const UF_AT_END = new RegExp(`(?:^|\\s)(${UF})[\\s.,;)]*$`, 'gi');
const EDGES = /^[\s,.;:/()–-]+|[\s,.;:/()–-]+$/g;
const SMALL_WORDS = /^(d[aeo]s?|e|a|o)$/i;

const plain = value =>
  value
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .trim();

const STATE_BY_NAME = Object.fromEntries(
  Object.entries(STATES).map(([uf, name]) => [plain(name), uf])
);

const trimEdges = value => value.replace(EDGES, '');

const titleCase = value => {
  if (value !== value.toLowerCase() && value !== value.toUpperCase())
    return value;
  return value
    .toLowerCase()
    .split(/\s+/)
    .map((word, index) =>
      index && SMALL_WORDS.test(word)
        ? word
        : word.charAt(0).toUpperCase() + word.slice(1)
    )
    .join(' ');
};

const splitSegments = value =>
  value
    .split(/[,;|/()]|\s[–-]\s|\s[–-]|[–-]\s/)
    .map(trimEdges)
    .filter(Boolean);

// The city is the last part of an address; a house number or complement glued
// to it ("Casa 01 Curitiba") and a trailing "bairro X" are dropped.
const cityFrom = segments => {
  for (let index = segments.length - 1; index >= 0; index -= 1) {
    const city = trimEdges(
      segments[index]
        .replace(/\bbairro\b.*$/i, '')
        .replace(/^.*\d\S*/, '')
        .replace(/^cidade\s+(?:de\s+)?/i, '')
    );
    if (/\p{L}{2}/u.test(city)) return titleCase(city);
  }
  return '';
};

const findUf = text => {
  const matches = [UF_AFTER_SEPARATOR, UF_CAPITALS, UF_AT_END].flatMap(
    pattern => [...text.matchAll(pattern)]
  );
  if (!matches.length) return null;
  const last = matches.reduce((a, b) => (b.index >= a.index ? b : a));
  return { uf: last[1].toUpperCase(), start: last.index, size: last[0].length };
};

const withState = (city, uf) => {
  if (!uf) return city;
  return `${city || STATES[uf]} - ${uf}`;
};

export const shortPlace = value => {
  let text = String(value || '')
    .replace(/\s+/g, ' ')
    .replace(/[,\s-]*\b(?:brasil|brazil)\b\s*\.?\s*$/i, '')
    .trim();
  if (!text) return '';

  const cep = text.match(CEP);
  const cepUf =
    cep &&
    CEP_RANGES.find(([last]) => Number(cep[1] + cep[2].charAt(0)) <= last)?.[1];
  if (cep) text = trimEdges(text.replace(CEP, ' , '));

  const found = findUf(text);
  if (found) {
    const before = cityFrom(splitSegments(text.slice(0, found.start)));
    const after = before
      ? ''
      : cityFrom(
          splitSegments(text.slice(found.start + found.size)).slice(0, 1)
        );
    return withState(before || after, found.uf);
  }

  const segments = splitSegments(text);
  const last = plain(segments[segments.length - 1] || '');
  if (last === 'brasilia') return 'Brasília - DF';
  const namedUf = STATE_BY_NAME[last];
  if (namedUf) {
    // São Paulo and Rio de Janeiro name both a city and a state: in a street
    // address they are the city.
    const isCity = ['SP', 'RJ'].includes(namedUf) && /\d/.test(text);
    const city = isCity ? STATES[namedUf] : cityFrom(segments.slice(0, -1));
    return withState(city, namedUf);
  }
  return withState(cityFrom(segments), cepUf) || trimEdges(text);
};

const PROFILE_KEYS = ['rotta_move_profile', 'rottaMoveProfile'];

const moveProfile = contact =>
  PROFILE_KEYS.map(key => contact?.custom_attributes?.[key]).find(
    profile => profile && typeof profile === 'object'
  ) || {};

// The state never ends up alone on the next line.
const stopPlace = value => shortPlace(value).replace(' - ', '\u00a0-\u00a0');

const withoutCurrentYear = label =>
  label.replaceAll(`/${new Date().getFullYear()}`, '');

// The two ends of the move, with the place and the date of each one.
export const moveStops = ({ contact, schedule, name = '', suffix = '' }) => {
  const profile = moveProfile(contact);
  const pickup =
    pickupDateLabel(schedule?.starts_on, schedule?.ends_on) ||
    suffix ||
    splitPickupName(name, '', true)[1] ||
    '';
  const delivery = pickupDateLabel(schedule?.delivery_on);
  return [
    { key: 'pickup', place: stopPlace(profile.origin), date: pickup },
    {
      key: 'delivery',
      place: stopPlace(profile.destination),
      date: delivery,
    },
  ].map(stop => ({ ...stop, shortDate: withoutCurrentYear(stop.date) }));
};
