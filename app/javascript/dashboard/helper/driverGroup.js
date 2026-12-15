import { shortPlace } from './rottaRoute';

// The driver's WhatsApp group: always the driver plus Kelvin and Caio.
// Whoever creates the group from his own WhatsApp is already in it; the
// extension leaves him out of the list. The client never goes in.
export const TEAM = [
  { label: 'Kelvin', phone: '5511965927865' },
  { label: 'Caio', phone: '5511991262866' },
];

export const GROUP_ARROW = '▶️';
const NAME_LIMIT = 100;

export const normalizePhone = value => {
  let digits = String(value || '').replace(/\D/g, '');
  if (digits.length === 10 || digits.length === 11) digits = `55${digits}`;
  return /^55[1-9][1-9]\d{8,9}$/.test(digits) ? digits : '';
};

// "2700", "2.700", "2.700,00", "R$ 2.700,00", "2700.50" -> number.
export const parseMoney = value => {
  const text = String(value ?? '')
    .replace(/[^\d.,]/g, '')
    .trim();
  if (!text) return null;
  let normalized = text;
  if (text.includes(',')) {
    normalized = text.replace(/\./g, '').replace(',', '.');
  } else if (/\.\d{3}(\.|$)/.test(text)) {
    normalized = text.replace(/\./g, '');
  }
  const number = Number(normalized);
  return Number.isFinite(number) && number > 0 ? number : null;
};

export const formatMoney = value => {
  const number = typeof value === 'number' ? value : parseMoney(value);
  if (number == null) return '';
  return `R$${number.toLocaleString('pt-BR', {
    minimumFractionDigits: 2,
    maximumFractionDigits: 2,
  })}`;
};

const place = value => shortPlace(value || '').trim();

// "João Pessoa - PB ▶️ Palhoça - SC (R$2.700,00)"
export const groupName = ({ origin, destination, value }) => {
  const route = [place(origin), place(destination)]
    .filter(Boolean)
    .join(` ${GROUP_ARROW} `);
  const money = formatMoney(value);
  return [route, money ? `(${money})` : '']
    .filter(Boolean)
    .join(' ')
    .slice(0, NAME_LIMIT);
};

const firstName = name =>
  String(name || '')
    .trim()
    .split(/\s+/)[0]
    ?.toLowerCase()
    .replace(/^./, letter => letter.toUpperCase()) || '';

export const defaultWelcome = ({ driverName, origin, destination }) => {
  const hello = firstName(driverName)
    ? `Olá, ${firstName(driverName)}! 👋`
    : 'Olá! 👋';
  const route = [place(origin), place(destination)]
    .filter(Boolean)
    .join(` ${GROUP_ARROW} `);
  return [
    hello,
    route
      ? `Este é o grupo do frete ${route}.`
      : 'Este é o grupo do seu frete com a Rotta.',
    'Por aqui combinamos coleta, entrega, documentos e qualquer ajuste da viagem.',
    'Qualquer dúvida, é só chamar. Boa viagem!',
    '',
    '*Rotta Brasil Express*',
  ].join('\n');
};

// The welcome the team saved: written once, used for every group. The
// driver's first name and the cities are kept as {motorista}, {origem} and
// {destino}, so each new group gets its own.
const WELCOME_KEY = 'rotta.groupWelcome';
const TOKENS = ['motorista', 'origem', 'destino'];

const welcomeValues = ({ driverName, origin, destination }) => ({
  motorista: firstName(driverName),
  origem: place(origin),
  destino: place(destination),
});

export const welcomeToTemplate = (text, context) => {
  const values = welcomeValues(context);
  let template = String(text || '');
  // Longest first, so "São Paulo - SP" is not cut by a shorter value.
  const escape = value => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  TOKENS.filter(key => values[key] && values[key].length >= 3)
    .sort((a, b) => values[b].length - values[a].length)
    .forEach(key => {
      // Whole words only: "Ana" must not turn "Ananias" into "{motorista}nias".
      const word = new RegExp(
        `(?<![\\p{L}\\p{N}])${escape(values[key])}(?![\\p{L}\\p{N}])`,
        'gu'
      );
      template = template.replace(word, `{${key}}`);
    });
  return template;
};

export const fillWelcome = (template, context) => {
  const values = welcomeValues(context);
  return String(template || '').replace(
    /\{(motorista|origem|destino)\}/g,
    (_, key) => values[key] || ''
  );
};

export const savedWelcome = () => {
  try {
    return localStorage.getItem(WELCOME_KEY) || '';
  } catch (error) {
    return '';
  }
};

export const saveWelcome = template => {
  try {
    if (template) localStorage.setItem(WELCOME_KEY, template);
    else localStorage.removeItem(WELCOME_KEY);
  } catch (error) {
    // Private mode: the text lasts until the page reloads.
  }
};

export const groupParticipants = ({ driverPhone, driverName }) => [
  {
    label: driverName ? `Motorista (${firstName(driverName)})` : 'Motorista',
    phone: normalizePhone(driverPhone),
  },
  ...TEAM,
];

export const groupJob = ({ name, driverPhone, driverName, welcome }) => ({
  name: String(name || '').trim(),
  welcome: String(welcome || '').trim(),
  participants: groupParticipants({ driverPhone, driverName }),
});

const toBase64Url = text => {
  const bytes = new TextEncoder().encode(text);
  let binary = '';
  bytes.forEach(byte => {
    binary += String.fromCharCode(byte);
  });
  return btoa(binary)
    .replace(/\+/g, '-')
    .replace(/\//g, '_')
    .replace(/=+$/, '');
};

// Pasted in a browser with the extension, it opens WhatsApp Web and asks to
// create the group.
export const groupLink = job =>
  `https://web.whatsapp.com/#rotta=${toBase64Url(JSON.stringify(job))}`;
