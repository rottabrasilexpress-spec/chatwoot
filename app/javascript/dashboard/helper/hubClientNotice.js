import { hubDayLabel, hubWrongNumber } from './rottaHubTrail';

// The message that tells the client a document is waiting for their
// signature. Only facts the chat knows: the document, the deadline and where
// the ClickSign invitation went. Never "att, Rotta": that text switches the AI.
export const NOTICE_DOCS = ['contract', 'inventory'];
const WAITING = ['sending', 'sent', 'viewed', 'partial'];

const customerOf = doc =>
  (doc?.signers || []).find(signer => signer.role === 'customer') || null;

// send    the text can go out
// signed  the client already signed
// wrong   the invitation went to another number: fix it before telling them
// null    nothing is waiting for the client
export const noticeStatus = (docKey, doc, contactPhone) => {
  if (!NOTICE_DOCS.includes(docKey) || !doc) return null;
  const customer = customerOf(doc);
  if (doc.state === 'signed') return 'signed';
  if (!WAITING.includes(doc.state)) return null;
  if (customer?.status === 'signed') return 'signed';
  if (customer?.status === 'refused') return null;
  return hubWrongNumber(doc, contactPhone) ? 'wrong' : 'send';
};

// "MARIA EXEMPLO 23/12/2026" -> "Maria". Nothing when it is not a name.
export const clientFirstName = name => {
  const word =
    String(name || '')
      .trim()
      .split(/\s+/)[0] || '';
  if (!/^\p{L}[\p{L}'’-]+$/u.test(word)) return '';
  return word
    .toLocaleLowerCase('pt-BR')
    .replace(/(^|['’-])\p{L}/gu, letter => letter.toLocaleUpperCase('pt-BR'));
};

const greeting = (name, hello = 'Olá') => {
  const first = clientFirstName(name);
  return first ? `${hello}, ${first}! Tudo bem?` : `${hello}! Tudo bem?`;
};

// The last day the link still works, in Brasília. ClickSign counts hours: a
// link that ends at 0h56 of the 25th is over for whoever leaves it to the 25th.
const SMALL_HOURS = 5;
const brasilia = moment => {
  const parts = new Intl.DateTimeFormat('en-CA', {
    timeZone: 'America/Sao_Paulo',
    year: 'numeric',
    month: '2-digit',
    day: '2-digit',
    hour: '2-digit',
    hourCycle: 'h23',
  }).formatToParts(moment);
  const get = type => parts.find(part => part.type === type).value;
  return {
    day: `${get('year')}-${get('month')}-${get('day')}`,
    hour: Number(get('hour')),
  };
};
export const signingDeadline = (doc, now = new Date()) => {
  const end = new Date(doc?.deadline_at || '');
  if (Number.isNaN(end.getTime())) return null;
  const { hour } = brasilia(end);
  const night = hour < SMALL_HOURS;
  const { day } = night
    ? brasilia(new Date(end.getTime() - SMALL_HOURS * 3600000))
    : { day: brasilia(end).day };
  const days = Math.round(
    (Date.parse(day) - Date.parse(brasilia(now).day)) / 86400000
  );
  return {
    day,
    days,
    over: end <= now,
    // "hoje à noite", "amanhã às 15h", "até 26/12 às 15h"
    when: night ? 'à noite' : `às ${hour}h`,
  };
};

const whereItArrives = customer =>
  customer?.phone
    ? 'A *ClickSign* manda uma mensagem aqui no seu WhatsApp, em uma conversa separada desta, com o link do documento.'
    : 'A *ClickSign* manda uma mensagem para você com o link do documento.';

const howToSign = check =>
  [
    '✍️ *Como assinar:*',
    '1️⃣ Abra a mensagem da ClickSign e toque no link',
    `2️⃣ ${check}`,
    '3️⃣ Toque em *Assinar* e depois em *Avançar*',
  ].join('\n');

const deadline = doc => {
  const limit = signingDeadline(doc);
  return limit ? `O link vale até *${hubDayLabel(limit.day)}*.` : '';
};

const closing =
  'Assim que assinar, me avise por aqui, por favor. E, se tiver qualquer dúvida, é só me chamar.';

const TEXTS = {
  contract: ({ name, doc }) => [
    greeting(name),
    '📄 *O contrato da sua mudança foi enviado para assinatura digital.*',
    whereItArrives(customerOf(doc)),
    howToSign('Confira os dados do contrato'),
    ['É bem rápido e você assina pelo próprio celular.', deadline(doc)]
      .filter(Boolean)
      .join(' '),
    closing,
  ],
  inventory: ({ name, doc }) => [
    greeting(name),
    '📋 *O inventário da sua mudança foi enviado para assinatura digital.*',
    'É um documento importante, guarde com você. Nele estão:',
    [
      '• Os dados do motorista e o WhatsApp dele, caso precise falar com ele',
      '• O veículo que fará o transporte, com a placa',
      '• A lista dos itens da sua mudança',
      '• Os endereços e a data da coleta',
    ].join('\n'),
    whereItArrives(customerOf(doc)),
    howToSign('Confira os dados e a lista de itens'),
    [
      'Se faltar algum item ou algo estiver diferente, me avise antes de assinar.',
      deadline(doc),
    ]
      .filter(Boolean)
      .join(' '),
    closing,
  ],
};

export const clientNotice = (docKey, { name, doc }) =>
  TEXTS[docKey]
    ? TEXTS[docKey]({ name, doc: doc || {} })
        .filter(Boolean)
        .join('\n\n')
    : '';

// The second message, for who got the document and has not signed it yet. It
// follows the moment: how long the link still lasts and whether the move is over.
const DOC_WORDS = {
  contract: 'contrato da sua mudança',
  inventory: 'inventário da sua mudança',
};
const WHY = {
  contract: 'É ele que confirma a sua mudança com a gente.',
  inventory:
    'Nele estão os dados do motorista, a placa do veículo e a lista dos seus itens.',
};
const urgency = doc => {
  const limit = signingDeadline(doc);
  if (!limit || limit.over) return '';
  if (limit.days <= 0)
    return `⏰ O link vale só até *hoje ${limit.when}*. Consegue assinar agora?`;
  if (limit.days === 1)
    return `⏰ O link vale só até *amanhã ${limit.when}*. Consegue assinar hoje?`;
  return `O link vale até *${hubDayLabel(limit.day)}*.`;
};

export const signingReminder = (docKey, { name, doc, delivered = false }) => {
  if (!DOC_WORDS[docKey]) return '';
  const what = `*${DOC_WORDS[docKey]}*`;
  const opening = delivered
    ? `Sua mudança já foi entregue e, para fechar a documentação, falta só a sua assinatura no ${what}.`
    : `Vi aqui que o ${what} ainda está esperando a sua assinatura. ${WHY[docKey]}`;
  return [
    greeting(name, 'Oi'),
    opening,
    urgency(doc || {}),
    '✍️ É rapidinho: procure a conversa da *ClickSign* aqui no seu WhatsApp, toque no link, confira os dados e toque em *Assinar*.',
    'Não achou a mensagem? Me fala que eu peço para enviar de novo.',
  ]
    .filter(Boolean)
    .join('\n\n');
};

// The first message goes out with the document; after a day it is a reminder.
const FRESH_MS = 20 * 3600000;
export const isReminderTime = (doc, now = Date.now()) =>
  now - Date.parse(doc?.sent_at || '') > FRESH_MS;
