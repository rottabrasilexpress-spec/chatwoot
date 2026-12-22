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

// "LUIZA GAVIOLI 23/12/2026" -> "Luiza". Nothing when it is not a name.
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

const greeting = name => {
  const first = clientFirstName(name);
  return first ? `Olá, ${first}! Tudo bem?` : 'Olá! Tudo bem?';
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
  const day = hubDayLabel(doc.deadline_at);
  return day ? `O link vale até *${day}*.` : '';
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
