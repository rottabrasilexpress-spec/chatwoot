import { evidence, plural, relativeDay } from './rottaCalendar';
import {
  signingDeadline,
  signingReminder,
  signingStage,
} from './hubClientNotice';
import { hubDayLabel } from './rottaHubTrail';
import { formatBRL } from './rottaPayments';

export const SIGNED_DOCS = { contract: 'Contrato', inventory: 'Inventário' };

// How long the client still has to sign: { text, tone }.
export const signingWhen = (item, now = new Date()) => {
  if (item.level === 'wrong')
    return { text: 'Foi para o número errado', tone: 'alert' };
  const limit = signingDeadline(item, now);
  if (item.level === 'expired' || limit?.over) {
    const day = limit && hubDayLabel(limit.day);
    return { text: day ? `Venceu em ${day}` : 'Venceu', tone: 'alert' };
  }
  if (!limit) return { text: 'Aguardando', tone: 'quiet' };
  if (limit.days <= 0)
    return { text: `Vence hoje ${limit.when}`, tone: 'alert' };
  if (limit.days === 1)
    return { text: `Vence amanhã ${limit.when}`, tone: 'soon' };
  return { text: `Vence em ${hubDayLabel(limit.day)}`, tone: 'quiet' };
};

// What the client is going to read. withLink: ClickSign sends the link together.
// sent: the document that has just gone out in the place of the expired one.
export const signingText = (row, { withLink = false, sent = null } = {}) => {
  const base = { name: row.name, delivered: row.over, linkSent: withLink };
  if (withLink && row.level === 'expired')
    return signingReminder(row.doc, {
      ...base,
      doc: sent,
      before: row,
      stage: 'resent',
    });
  return signingReminder(row.doc, {
    ...base,
    doc: row,
    stage: signingStage(row),
  });
};

// "Lembrar mais tarde" says when: the same times as Signatures.pause_for.
export const signingPause = level => {
  if (['today', 'tomorrow'].includes(level)) return 'em 4 horas';
  return level === 'expired' ? 'em 3 dias' : 'amanhã';
};

const DAY_MS = 86400000;
const dayAfter = (day, count) =>
  new Date(Date.parse(day) + count * DAY_MS).toISOString().slice(0, 10);

// Paid today or yesterday: the pop-up opens by itself.
export const isFreshlyPaid = ({ finish }, today) =>
  Boolean(finish.paid_on) && finish.paid_on >= dayAfter(today, -1);

// "Ainda não": the same time as Finish.pause_for on the server.
export const finishPause = ({ finish }, today) =>
  finish.delivery_on && finish.delivery_on > today
    ? `em ${hubDayLabel(dayAfter(finish.delivery_on, 1))}`
    : 'amanhã';

const deliveryCheck = ({ finish, proof }, today) => {
  if (!finish.delivered && !finish.delivery_on)
    return {
      key: 'delivery',
      tone: 'ask',
      text: 'Sem dia de entrega no calendário',
      detail: 'Finalize só se já foi entregue.',
    };
  if (!finish.delivered && finish.delivery_on === today)
    return {
      key: 'delivery',
      tone: 'ask',
      text: 'A entrega está marcada para hoje',
      detail: 'Finalize só se já foi entregue.',
    };
  if (!finish.delivered && finish.delivery_on > today)
    return {
      key: 'delivery',
      tone: 'ask',
      text: `A entrega está marcada para ${hubDayLabel(finish.delivery_on)}`,
      detail: 'Finalize só se já foi entregue. O calendário passa para hoje.',
    };
  if (!finish.delivered)
    return {
      key: 'delivery',
      tone: 'ask',
      text: `A entrega era ${relativeDay(finish.delivery_on, today)}`,
      detail: 'Ninguém confirmou na conversa. Finalize só se já foi entregue.',
    };
  return {
    key: 'delivery',
    tone: 'ok',
    text: `Entregue ${relativeDay(finish.delivery_on, today)}`,
    quote: proof?.quote || '',
    detail: proof?.quote
      ? evidence(proof)
      : proof?.by && `Marcado por ${proof.by}`,
  };
};

const paymentCheck = ({ finish }) => {
  if (!finish.parcels)
    return { key: 'payment', tone: 'todo', text: 'Pagamentos fora do hub' };
  if (finish.paid)
    return {
      key: 'payment',
      tone: 'ok',
      text: 'Pagamento completo',
      detail: `${formatBRL(finish.total)} em ${plural(finish.parcels, 'parcela', 'parcelas')}`,
    };
  return {
    key: 'payment',
    tone: 'todo',
    text: `Falta receber ${formatBRL(finish.remaining)}`,
    detail: `${finish.paid_parcels} de ${plural(finish.parcels, 'parcela paga', 'parcelas pagas')}`,
  };
};

const documentCheck = ({ finish, signing }, key, now) => {
  const name = SIGNED_DOCS[key];
  if (finish[key] === 'signed')
    return { key, tone: 'ok', text: `${name} assinado` };
  const open = (signing || []).find(({ doc }) => doc === key);
  if (open)
    return {
      key,
      tone: 'warn',
      text: `${name} sem a assinatura do cliente`,
      detail: `${signingWhen(open, now).text}. Depois de finalizar, o chat não pede mais.`,
    };
  const sent = finish[key] && !['missing', 'archived'].includes(finish[key]);
  return {
    key,
    tone: 'quiet',
    text: sent ? `${name} sem todas as assinaturas` : `${name} não foi enviado`,
  };
};

// Everything the team looks at before calling a move finished. Only the
// delivery and the payment hold it back: the rest is said, not demanded.
export const finishChecks = (row, today, now = new Date()) =>
  [
    deliveryCheck(row, today),
    paymentCheck(row),
    documentCheck(row, 'contract', now),
    documentCheck(row, 'inventory', now),
    row.finish.other_move && {
      key: 'other',
      tone: 'todo',
      text: 'Tem outra mudança em aberto',
      detail: 'A etiqueta fica em Clientes Fechados até ela acabar.',
    },
    row.finish.attention && {
      key: 'attention',
      tone: 'warn',
      text: 'Está com Caio Atenção',
      detail: 'A etiqueta continua na conversa.',
    },
  ].filter(Boolean);

const HOW = { chat: 'Avisado', clicksign: 'Lembrete enviado' };
// "Avisado hoje às 09:12 por Caio"
export const askedText = (asked, today) => {
  if (!asked?.at) return '';
  const date = new Date(asked.at);
  const part = options =>
    new Intl.DateTimeFormat('en-CA', {
      timeZone: 'America/Sao_Paulo',
      hourCycle: 'h23',
      ...options,
    }).format(date);
  const day = part({ year: 'numeric', month: '2-digit', day: '2-digit' });
  const time = part({ hour: '2-digit', minute: '2-digit' });
  const by = asked.by ? ` por ${asked.by}` : '';
  return `${HOW[asked.how] || HOW.chat} ${relativeDay(day, today)} às ${time}${by}`;
};
