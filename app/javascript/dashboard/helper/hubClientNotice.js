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

// " de Curitiba para Cuiabá", when both cities are known and different.
const routeOf = move =>
  move?.from && move?.to && move.from !== move.to
    ? ` de ${move.from} para ${move.to}`
    : '';

const TEXTS = {
  contract: ({ name, doc, move }) => [
    greeting(name),
    `📄 *O contrato da sua mudança${routeOf(move)} foi enviado para assinatura digital.*`,
    whereItArrives(customerOf(doc)),
    howToSign('Confira os dados do contrato'),
    ['É bem rápido e você assina pelo próprio celular.', deadline(doc)]
      .filter(Boolean)
      .join(' '),
    closing,
  ],
  inventory: ({ name, doc, move }) => [
    greeting(name),
    `📋 *O inventário da sua mudança${routeOf(move)} foi enviado para assinatura digital.*`,
    'É um documento importante, guarde com você. Nele estão:',
    [
      move?.driver
        ? `• Os dados do motorista, *${clientFirstName(move.driver)}*, e o WhatsApp dele, caso precise falar com ele`
        : '• Os dados do motorista e o WhatsApp dele, caso precise falar com ele',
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

export const clientNotice = (docKey, { name, doc, move }) =>
  TEXTS[docKey]
    ? TEXTS[docKey]({ name, doc: doc || {}, move })
        .filter(Boolean)
        .join('\n\n')
    : '';

// The driver signs the inventory and the service order. He is not the client:
// short, and only about his part.
const DRIVER_DOC = {
  inventory: 'o inventário da mudança',
  service_order: 'a ordem de serviço da mudança',
};
export const driverNotice = (docKey, { name, doc, move }) =>
  [
    greeting(name, 'Oi'),
    `Enviei ${DRIVER_DOC[docKey]}${routeOf(move)} para você assinar pelo celular.`,
    'O link chega aqui no WhatsApp, em uma conversa da *ClickSign*. É só abrir, conferir os dados e tocar em *Assinar*.',
    deadline(doc || {}),
  ]
    .filter(Boolean)
    .join('\n\n');

// The second message, for who got the document and has not signed it yet. Each
// moment has its own words:
//   waiting   first reminder          again    somebody already reminded
//   tomorrow  last full day           today    the link ends today
//   expired   the link is over        resent   a new link has just gone out
//   wrong     the link went to another number
const DOC_WORDS = {
  contract: 'contrato da sua mudança',
  inventory: 'inventário da sua mudança',
};
const WHY = {
  contract: 'É ele que confirma a sua mudança com a gente.',
  inventory:
    'Nele estão os dados do motorista, a placa do veículo e a lista dos seus itens.',
};
export const signingStage = ({ level, asked } = {}) => {
  if (['expired', 'wrong', 'today', 'tomorrow'].includes(level)) return level;
  return asked ? 'again' : 'waiting';
};
const stageOf = (stage, limit) => {
  if (!limit || !['waiting', 'again'].includes(stage)) return stage;
  if (limit.over) return 'expired';
  if (limit.days <= 0) return 'today';
  return limit.days === 1 ? 'tomorrow' : stage;
};
const until = limit =>
  limit ? `O link vale até *${hubDayLabel(limit.day)}*.` : '';
const ended = limit => (limit ? ` em *${hubDayLabel(limit.day)}*` : '');

const MOMENTS = {
  waiting: ({ what, why, delivered, limit }) => [
    delivered
      ? `Sua mudança já foi entregue e, para fechar a documentação, falta só a sua assinatura no ${what}.`
      : `Vi aqui que o ${what} ainda está esperando a sua assinatura. ${why}`,
    until(limit),
  ],
  again: ({ what, delivered, limit }) => [
    `Passando de novo por causa do ${what}, que ainda está sem a sua assinatura.${delivered ? ' É só isso que falta para fechar a documentação.' : ''}`,
    'Ficou alguma dúvida ou tem algum dado para corrigir? Me fala por aqui que eu vejo com você antes de assinar.',
    until(limit),
  ],
  tomorrow: ({ what, delivered, limit }) => [
    `${delivered ? 'Sua mudança já foi entregue e falta só' : 'Falta só'} a sua assinatura no ${what}.`,
    `⏰ O link vale só até *amanhã ${limit.when}*. Consegue assinar hoje?`,
  ],
  today: ({ what, delivered, limit }) => [
    `${delivered ? 'Sua mudança já foi entregue e falta só' : 'Falta só'} a sua assinatura no ${what}.`,
    `⏰ O link vale só até *hoje ${limit.when}*. Consegue assinar agora?`,
  ],
  expired: ({ what, limit }) => [
    `O link para assinar o ${what} venceu${ended(limit)}, antes da sua assinatura.`,
    'Vou pedir um link novo e ele chega aqui no seu WhatsApp, em uma conversa da *ClickSign*. Quando chegar, é só abrir e assinar.',
    'Se algum dado do documento mudou, me fala antes, por favor.',
  ],
  resent: ({ what, limit, ended: before }) => [
    `O link para assinar o ${what} venceu${ended(before)}, antes da sua assinatura, então acabei de enviar um novo.`,
    until(limit),
  ],
  wrong: ({ what }) => [
    `Vou enviar de novo o ${what}, agora para este WhatsApp. O link chega em uma conversa da *ClickSign*, separada desta.`,
    'Se chegou algum link em outro número, pode desconsiderar.',
  ],
};
const FIND_LINK = [
  '✍️ É rapidinho: procure a conversa da *ClickSign* aqui no seu WhatsApp, toque no link, confira os dados e toque em *Assinar*.',
  'Não achou a mensagem? Me fala que eu peço para enviar de novo.',
];
const NEW_LINK = [
  '✍️ Ele chega em uma conversa da *ClickSign*, separada desta. É só tocar no link, conferir os dados e tocar em *Assinar*.',
  'Qualquer dúvida, me chama aqui.',
];
const LINK_ARRIVED = [
  '✍️ A *ClickSign* acabou de mandar o link aqui no seu WhatsApp, em uma conversa separada desta. É só tocar no link, conferir os dados e tocar em *Assinar*.',
  'Qualquer dúvida, me chama aqui.',
];

// linkSent: the ClickSign message goes out together with this one.
// before: the document that expired, when `doc` is already the new one.
export const signingReminder = (
  docKey,
  {
    name,
    doc,
    before = null,
    delivered = false,
    stage = 'waiting',
    linkSent = false,
  }
) => {
  if (!DOC_WORDS[docKey]) return '';
  const limit = signingDeadline(doc);
  const moment = stageOf(stage, limit);
  const arrived = moment === 'resent' ? NEW_LINK : LINK_ARRIVED;
  const how = linkSent ? arrived : FIND_LINK;
  return [
    greeting(name, 'Oi'),
    ...MOMENTS[moment]({
      what: `*${DOC_WORDS[docKey]}*`,
      why: WHY[docKey],
      delivered,
      limit,
      ended: signingDeadline(before),
    }),
    ...(['expired', 'wrong'].includes(moment) ? [] : how),
  ]
    .filter(Boolean)
    .join('\n\n');
};

// The first message goes out with the document; after a day it is a reminder.
const FRESH_MS = 20 * 3600000;
export const isReminderTime = (doc, now = Date.now()) =>
  now - Date.parse(doc?.sent_at || '') > FRESH_MS;
