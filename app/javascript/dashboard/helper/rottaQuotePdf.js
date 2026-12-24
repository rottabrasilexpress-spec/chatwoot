// The PDF of ONE quote of the timeline, with the amount and the list of that
// quote and never of a newer one. A whole quote is read from the message the
// client received. A recalculation and a discount are sent in pieces, so their
// sheet is written again here from the quote's own data.
import {
  parseQuoteText,
  quoteIssues,
} from 'dashboard/routes/dashboard/quotePdf/quoteParser.js';
import { formatBRL, parseBRL, sameAmount } from './rottaQuoteHistory';

const oneLine = text =>
  String(text || '')
    .replace(/\s+/g, ' ')
    .trim();
const two = number => String(number).padStart(2, '0');

// Some quotes went out with "CLIENTE: Não informado", and a name saved in
// WhatsApp can be only a dot or an emoji. None of it can go on a sheet.
const NO_NAME =
  /^(n[ãa]o informad[oa]|pendente|a confirmar|sem nome|cliente)$/i;
export const realName = name => {
  const clean = oneLine(
    String(name || '').replace(
      /\p{Extended_Pictographic}|\u200d|\ufe0f|[*_]/gu,
      ''
    )
  );
  return /\p{L}{2}/u.test(clean) && !NO_NAME.test(clean) ? clean : '';
};

// The calculator's service lines also carry notes for the team ("a tabela não
// cobra", "CONFERIR MONTAGEM"): only what is recognised here reaches a client.
const COUNTS = [
  [/^Ajudantes:\s*\d+\s*\((\d+) origem, (\d+) destino\)$/i, 'helpers'],
  [/^Desmontagem (\d+)\s*×/i, 'takeApart'],
  [/^Montagem (\d+)\s*×/i, 'putTogether'],
  [/^Desmontar n[ao] (?:origem|destino) \((\d+)\)\s*:/i, 'takeApartAll'],
  [/^Montar n[ao] (?:origem|destino) \((\d+)\)\s*:/i, 'putTogetherAll'],
];

export const clientServices = lines => {
  const found = {};
  (lines || []).forEach(line => {
    const text = oneLine(line).replace(/^[^\p{L}\p{N}]+/u, '');
    COUNTS.forEach(([pattern, name]) => {
      const match = text.match(pattern);
      if (!match) return;
      const [origin, destination = 0] = match.slice(1).map(Number);
      const before = found[name] || [0, 0];
      found[name] = [before[0] + origin, before[1] + destination];
    });
  });
  const [helpersOrigin, helpersDestination] = found.helpers || [0, 0];
  return {
    helpersOrigin,
    helpersDestination,
    takeApart: (found.takeApartAll || found.takeApart || [0])[0],
    putTogether: (found.putTogetherAll || found.putTogether || [0])[0],
  };
};

const duties = ({
  helpersOrigin,
  helpersDestination,
  takeApart,
  putTogether,
}) =>
  [
    (helpersOrigin || !helpersDestination) && 'carga',
    (helpersDestination || !helpersOrigin) && 'descarga',
    takeApart && 'desmontagem dos móveis',
    putTogether && 'montagem dos móveis',
  ].filter(Boolean);

const sheetOf = (quote, { client, origin, destination, modality }) => {
  const services = clientServices(quote.services);
  const helpers = services.helpersOrigin + services.helpersDestination;
  const furniture = services.takeApart + services.putTogether;
  const total = parseBRL(quote.value);
  const alone = parseBRL(quote.transport_only) || total;
  const split = !sameAmount(total, alone);
  const included = split || helpers || furniture;
  return [
    `ORÇAMENTO ${quote.previous_code ? 'ATUALIZADO' : 'FINAL'} - ROTTA BRASIL EXPRESS`,
    `CLIENTE: ${oneLine(client)}`,
    `ORIGEM: ${oneLine(quote.origin || origin)}`,
    `DESTINO: ${oneLine(quote.destination || destination)}`,
    `COLETA: ${oneLine(quote.collection_date)}`,
    `MODALIDADE: ${oneLine(modality)}`,
    'INVESTIMENTO',
    ...(split
      ? [
          'OPÇÃO 1: TRANSPORTE + SERVIÇOS',
          `Valor: ${formatBRL(total)}`,
          'OPÇÃO 2: SOMENTE TRANSPORTE',
          `(O cliente se responsabiliza por: ${duties(services).join(', ')})`,
          `Valor: ${formatBRL(alone)}`,
        ]
      : [
          included ? 'TRANSPORTE + SERVIÇOS' : 'TRANSPORTE',
          `Valor: ${formatBRL(total)}`,
        ]),
    'Parcelamos em até 12x no cartão de crédito',
    'SERVIÇOS',
    helpers &&
      `AJUDANTES: Incluso | TOTAL: [${helpers}] | ORIGEM: [${services.helpersOrigin}] | DESTINO: [${services.helpersDestination}]`,
    furniture &&
      `MONTAGEM/DESMONTAGEM: Incluso | TOTAL: [${furniture}] | DESMONTAGEM ORIGEM: [${services.takeApart}] | MONTAGEM DESTINO: [${services.putTogether}]`,
    'INVENTÁRIO',
    ...(quote.items || [])
      .filter(item => oneLine(item?.name))
      .map(
        item => `• [${two(Number(item.quantity) || 1)}] ${oneLine(item.name)}`
      ),
    'VALIDADE: Uma semana corrida (7 dias)',
  ]
    .filter(Boolean)
    .join('\n');
};

// The amounts of the sheet are the ones of this quote, and no other.
const matches = (data, quote) => {
  const amounts = data.options.map(option => option.value).filter(Boolean);
  const wanted = [quote.value, quote.transport_only]
    .map(parseBRL)
    .filter(Boolean);
  return (
    amounts.length > 0 &&
    amounts.every(amount => wanted.some(value => sameAmount(value, amount))) &&
    wanted.every(value => amounts.some(amount => sameAmount(value, amount)))
  );
};

const VALID_FOR = 7 * 86400000;

/**
 * @param {string} code - the quote of the timeline
 * @param {Array} history - every quote, as the server gives them
 * @param {Object} profile - { client, origin, destination } of the move profile
 * @returns {Object|null} { data, at, missing, expired }: what the PDF prints,
 * the day it was sent and what is missing to make it
 */
export const quotePdfOf = (code, history, profile = {}, now = new Date()) => {
  const byCode = new Map((history || []).map(quote => [quote.code, quote]));
  const quote = byCode.get(code);
  if (!quote) return null;

  const received = quote.text ? parseQuoteText(quote.text) : null;
  let data = received && matches(received, quote) ? received : null;
  let first = received;
  if (!data) {
    // The first quote of the chain tells how the client and the kind of
    // service were written.
    for (
      let older = byCode.get(quote.previous_code), steps = 0;
      !first && older && steps < 30;
      older = byCode.get(older.previous_code), steps += 1
    )
      first = older.text ? parseQuoteText(older.text) : null;
    data = parseQuoteText(
      sheetOf(quote, {
        client: realName(first?.client) || realName(profile.client),
        origin: profile.origin,
        destination: profile.destination,
        modality: first?.modality,
      })
    );
    if (!matches(data, quote)) return null;
  }
  data = {
    ...data,
    client: realName(data.client) || realName(profile.client),
  };
  const at = new Date(quote.at);
  return {
    data,
    at,
    missing: quoteIssues(data)
      .filter(issue => issue.blocking)
      .map(issue => issue.field),
    withoutItems: !data.items.length,
    expiredAt: now - at > VALID_FOR ? new Date(at.getTime() + VALID_FOR) : null,
  };
};

export const quotePdfName = (fileName, at) => {
  const [day, month] = new Intl.DateTimeFormat('pt-BR', {
    timeZone: 'America/Sao_Paulo',
    day: '2-digit',
    month: '2-digit',
  })
    .format(at)
    .split('/');
  return fileName.replace(/\.pdf$/i, `-${day}-${month}.pdf`);
};
