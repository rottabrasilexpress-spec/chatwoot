import { reactive } from 'vue';
import { useAlert } from 'dashboard/composables';
import { may } from './rottaTeam';

// The client's payments as the chat shows them: the hub owns the parcels
// (they come with the signature trail) and custom_attributes.rotta_payments
// adds what the chat knows. Mirrors RottaHub::Payments in the backend.
export const PAYMENTS_ATTRIBUTE = 'rotta_payments';

export const STAGE_META = {
  sinal: { name: 'Sinal', long: 'Sinal', icon: 'i-lucide-signature' },
  coleta: { name: 'Coleta', long: 'Parcela da coleta', icon: 'i-lucide-truck' },
  entrega: {
    name: 'Entrega',
    long: 'Parcela da entrega',
    icon: 'i-lucide-house',
  },
};

const cents = value => Math.round((Number(value) || 0) * 100) / 100;
const list = value => (Array.isArray(value) ? value : []);

export const formatBRL = value =>
  new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' })
    .format(Number(value) || 0)
    .replace(/\u00a0/g, ' ');

// "1.100,50", "1100.5" and "R$ 1.100" all mean money; null when it is not.
export const parseMoney = value => {
  const text = String(value ?? '')
    .replace(/[R$\s]/gi, '')
    .trim();
  if (!/^\d[\d.,]*$/.test(text)) return null;
  const normal =
    text.includes(',') || /^\d{1,3}(\.\d{3})+$/.test(text)
      ? text.replace(/\./g, '').replace(',', '.')
      : text;
  const amount = Number(normal);
  return Number.isFinite(amount) ? cents(amount) : null;
};

const saoPauloDay = date =>
  new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Sao_Paulo' }).format(
    date
  );
export const today = (now = new Date()) => saoPauloDay(now);

// Day of a date or of a moment, always on the Brasília calendar.
export const dayOf = value => {
  const text = String(value || '');
  if (/^\d{4}-\d{2}-\d{2}$/.test(text)) return text;
  const date = new Date(text);
  return text && !Number.isNaN(date.getTime()) ? saoPauloDay(date) : '';
};

const daysBetween = (from, to) =>
  Math.round(
    (Date.parse(`${to}T12:00:00Z`) - Date.parse(`${from}T12:00:00Z`)) /
      86_400_000
  );

export const shortDay = value => {
  const day = dayOf(value);
  return day ? `${day.slice(8)}/${day.slice(5, 7)}` : '';
};

export const dayAndTime = value => {
  const text = String(value || '');
  if (!text.includes('T')) return shortDay(text);
  const date = new Date(text);
  if (Number.isNaN(date.getTime())) return '';
  const time = new Intl.DateTimeFormat('pt-BR', {
    timeZone: 'America/Sao_Paulo',
    hour: '2-digit',
    minute: '2-digit',
  }).format(date);
  return `${shortDay(text)} às ${time}`;
};

export const paymentsEntry = (contact, freightId) =>
  contact?.custom_attributes?.[PAYMENTS_ATTRIBUTE]?.freights?.[freightId] || {};

// Payments start with the signed contract, like the rest of the closing, and
// end when the client gives up (helper/moveCancel).
export const hasPayments = freight =>
  freight?.status !== 'canceled' &&
  list(freight?.payments?.stages).length > 0 &&
  freight?.docs?.contract?.state === 'signed';

// The pickup and the delivery day of this freight as the calendar shows them,
// or the contract's when the chat's dates are about another move. People agree
// on another day by message and the contract stays as it was signed. Mirrors
// Rotta::Calendar::FreightDates in the backend.
const MAX_DAYS_APART = 12;
export const calendarDays = (freight, schedule, freights = []) => {
  const signed = {
    coleta: dayOf(freight?.collection_date),
    entrega: dayOf(freight?.delivery_date),
  };
  const start = dayOf(schedule?.starts_on);
  if (!start || !signed.coleta) return signed;
  const end = dayOf(schedule.ends_on) || start;
  const daysApart = item => {
    const day = dayOf(item?.collection_date);
    if (!day) return Infinity;
    if (day >= start && day <= end) return 0;
    return Math.min(
      Math.abs(daysBetween(start, day)),
      Math.abs(daysBetween(end, day))
    );
  };
  const apart = daysApart(freight);
  const isOther = list(freights).some(
    item => item.id !== freight.id && daysApart(item) < apart
  );
  if (apart > MAX_DAYS_APART || isOther) return signed;
  return {
    coleta: apart === 0 ? signed.coleta : start,
    entrega:
      dayOf(schedule.delivery_on) ||
      (signed.entrega >= start ? signed.entrega : ''),
  };
};

// The deposit is due when the contract is signed; the others on the day of the
// calendar. Another day chosen in the hub stays.
const CONTRACT_DAY = { coleta: 'collection_date', entrega: 'delivery_date' };
const dueDay = (freight, stage, days) => {
  const due = dayOf(stage.due_date);
  if (stage.key === 'sinal') {
    return dayOf(freight?.docs?.contract?.done_at) || due;
  }
  const isContractDay =
    due && due === dayOf(freight?.[CONTRACT_DAY[stage.key]]);
  return isContractDay ? days[stage.key] : due;
};

// "The totals differ" goes away as soon as the hub has the charged total.
const isSolved = (review, total) =>
  review?.reason === 'valor_diferente' &&
  Math.abs(total - Number(review.amount)) <= Math.max(5, total * 0.01);

const stageStatus = (stage, now) => {
  if (stage.paid) return 'paid';
  if (stage.review) return 'review';
  if (!stage.dueDay) return stage.received > 0 ? 'partial' : 'waiting';
  const delay = daysBetween(stage.dueDay, today(now));
  // One day of grace for the deposit: the contract is often signed at night.
  if (delay > (stage.key === 'sinal' ? 1 : 0)) return 'late';
  if (delay >= 0) return 'today';
  return stage.received > 0 ? 'partial' : 'waiting';
};

export const paymentView = (
  contact,
  freight,
  now = new Date(),
  schedule = null
) => {
  if (!hasPayments(freight)) return null;
  const days = calendarDays(
    freight,
    schedule,
    contact?.custom_attributes?.rotta_hub?.freights
  );
  const entry = paymentsEntry(contact, freight.id);
  const hubTotal = freight.payments.stages.reduce(
    (sum, stage) =>
      sum +
      cents(stage.amount) +
      (Number(entry.stages?.[stage.key]?.adjust?.amount) || 0),
    0
  );
  const stages = freight.payments.stages.map(stage => {
    const saved = entry.stages?.[stage.key] || {};
    const paid = stage.paid === true;
    const amount = cents(stage.amount);
    const due = Math.max(
      cents(amount + (Number(saved.adjust?.amount) || 0)),
      0
    );
    const received = paid ? due : cents(Math.min(saved.received || 0, due));
    const view = {
      key: stage.key,
      ...STAGE_META[stage.key],
      percent: Number(stage.percent) || 0,
      amount,
      due,
      received,
      remaining: Math.max(cents(due - received), 0),
      paid,
      paidAt: paid ? saved.paid_at || stage.paid_at || '' : '',
      dueDay: dueDay(freight, stage, days),
      adjust: saved.adjust || null,
      review:
        paid || isSolved(saved.review, hubTotal) ? null : saved.review || null,
      source: paid ? saved.source || null : null,
      promise: paid ? null : saved.promise || null,
    };
    return { ...view, status: stageStatus(view, now) };
  });
  const total = cents(stages.reduce((sum, stage) => sum + stage.due, 0));
  const received = cents(
    stages.reduce((sum, stage) => sum + stage.received, 0)
  );
  const next = stages.find(stage => !stage.paid) || null;
  // "40%" only while the parcel is still that part of the total.
  const contracted = stages.reduce((sum, stage) => sum + stage.amount, 0);
  stages.forEach(stage => {
    stage.isShare =
      Math.abs(stage.amount - (contracted * stage.percent) / 100) < 0.02;
  });
  return {
    freight,
    days,
    stages,
    total,
    received,
    remaining: Math.max(cents(total - received), 0),
    next,
    review: stages.find(stage => stage.status === 'review') || null,
    paidCount: stages.filter(stage => stage.paid).length,
    log: list(entry.log),
  };
};

// The freight the payments belong to: signed, still open and active first.
export const currentPaymentFreight = freights => {
  const signed = list(freights).filter(hasPayments);
  const open = item => item.payments.stages.some(stage => !stage.paid);
  return (
    signed.find(item => open(item) && item.status === 'active') ||
    signed.find(open) ||
    signed[0] ||
    null
  );
};

// Another total for the move: the difference goes to the parcels still open, in
// proportion to their size (40 and 40: half each). What was paid does not
// change and no parcel goes below what already came in. Works in whole cents,
// so the parcels always add up to the total. `problem` says why it cannot be.
export const splitTotal = (view, newTotal) => {
  const toCents = value => Math.round((Number(value) || 0) * 100);
  const open = view.stages.filter(stage => !stage.paid);
  const minimum = stage =>
    Math.max(toCents(stage.received), toCents(stage.adjust?.amount) + 1, 1);
  const total = toCents(newTotal);
  const fixed = view.stages
    .filter(stage => stage.paid)
    .reduce((sum, stage) => sum + toCents(stage.due), 0);
  const floor = open.reduce((sum, stage) => sum + minimum(stage), fixed);
  if (!open.length) return { problem: 'Todas as parcelas já foram pagas.' };
  if (total < floor)
    return {
      problem: view.received
        ? `Já entraram ${formatBRL(view.received)}. O novo total precisa ser maior.`
        : 'Informe um valor maior.',
    };
  const parts = Object.fromEntries(
    view.stages.map(stage => [stage.key, toCents(stage.due)])
  );
  // A parcel that would go below its minimum stays there; the others share.
  let sharing = open;
  while (sharing.length) {
    const group = sharing;
    const kept = view.stages
      .filter(stage => !group.includes(stage))
      .reduce((sum, stage) => sum + parts[stage.key], 0);
    const before = group.reduce((sum, stage) => sum + toCents(stage.due), 0);
    let rest = total - kept - before;
    let weight = group.reduce((sum, stage) => sum + (stage.percent || 1), 0);
    group.forEach(stage => {
      const part = Math.round((rest * (stage.percent || 1)) / weight);
      parts[stage.key] = toCents(stage.due) + part;
      rest -= part;
      weight -= stage.percent || 1;
    });
    const short = group.filter(stage => parts[stage.key] < minimum(stage));
    if (!short.length) break;
    short.forEach(stage => {
      parts[stage.key] = minimum(stage);
    });
    sharing = group.filter(stage => !short.includes(stage));
  }
  return {
    difference: cents((total - toCents(view.total)) / 100),
    amounts: Object.fromEntries(
      Object.entries(parts).map(([key, value]) => [key, value / 100])
    ),
  };
};

// A total far from the current one is often a zero too many or too few: the
// person confirms it once more. '' when the change is an ordinary one.
const FAR_CHANGE = 0.3;
export const farTotalText = (current, next) => {
  const [before, after] = [Number(current) || 0, Number(next) || 0];
  if (before <= 0 || after <= 0) return '';
  if (Math.abs(after - before) / before <= FAR_CHANGE) return '';
  const isMore = after > before;
  const times = isMore ? after / before : before / after;
  const size =
    times >= 2
      ? `${times.toLocaleString('pt-BR', { maximumFractionDigits: 1 })} vezes ${isMore ? 'maior' : 'menor'}`
      : `${Math.round((Math.abs(after - before) / before) * 100)}% ${isMore ? 'maior' : 'menor'}`;
  return `${formatBRL(after)} é ${size} que o valor atual, de ${formatBRL(before)}. Confira se não tem um zero a ${isMore ? 'mais' : 'menos'}.`;
};

export const dueText = (stage, now = new Date()) => {
  if (!stage || stage.paid || !stage.dueDay) return '';
  const delay = daysBetween(stage.dueDay, today(now));
  if (stage.key === 'sinal') {
    if (delay <= 0) return 'Contrato assinado hoje';
    return delay === 1
      ? 'Contrato assinado ontem'
      : `Contrato assinado há ${delay} dias`;
  }
  if (delay === 0) return 'Vence hoje';
  if (delay === -1) return 'Vence amanhã';
  if (delay < 0) return `Vence em ${shortDay(stage.dueDay)}`;
  return delay === 1 ? 'Venceu ontem' : `Venceu há ${delay} dias`;
};

// One mark for the header and for the conversation list.
export const paymentMark = view => {
  if (!view) return null;
  const fraction = `${view.paidCount}/${view.stages.length}`;
  if (!view.next) return { tone: 'paid', text: 'Pago', label: 'Tudo pago' };
  if (view.review) {
    return {
      tone: 'review',
      text: 'Conferir',
      label: `${view.review.long}: conferir pagamento`,
    };
  }
  const late = view.next.status === 'late';
  // Part of this parcel already came in: the capsule says what is missing.
  const part = view.next.received > 0 ? view.next.remaining : 0;
  return {
    tone: late || view.next.status === 'today' ? view.next.status : 'waiting',
    text: part ? `${fraction} · falta ${formatBRL(part)}` : fraction,
    short: fraction,
    label: `${fraction} parcelas pagas.${part ? ` ${view.next.long}: entraram ${formatBRL(view.next.received)}.` : ''} Falta ${formatBRL(view.remaining)}. ${view.next.long}: ${dueText(view.next).toLowerCase() || 'sem data'}`,
  };
};

const REVIEW_TEXT = {
  agendado: 'O comprovante é de um Pix agendado: ainda não caiu.',
  sem_valor: 'O comprovante chegou, mas o valor não dá para ler.',
  sem_recebedor: 'O comprovante não mostra para quem foi o pagamento.',
  sem_data: 'O comprovante não mostra a data.',
  data_futura: 'O comprovante tem uma data que ainda não chegou.',
  acima_do_total: 'O valor não combina com as parcelas em aberto.',
  cliente_disse: 'O cliente disse que pagou, mas não há comprovante.',
  nao_caiu: 'A equipe avisou que o pagamento ainda não caiu.',
  dois_fretes: 'O cliente tem dois fretes em aberto: confira de qual é.',
  anterior_aberta: 'A parcela seguinte já foi paga e esta continua aberta.',
  valor_diferente:
    'O total cobrado na conversa é diferente do total que está no hub.',
};
export const reviewText = review =>
  review?.reason === 'outro_recebedor'
    ? `O pagamento foi para outra pessoa${review.payee ? `: ${review.payee}` : ''}.`
    : REVIEW_TEXT[review?.reason] || 'Confira este pagamento.';

const METHODS = { pix: 'Pix', cartao: 'cartão', boleto: 'boleto', ted: 'TED' };
export const sourceText = source => {
  const method = METHODS[source?.method] ? `, ${METHODS[source.method]}` : '';
  if (source?.kind === 'comprovante')
    return `Comprovante lido pela IA${method}`;
  if (source?.kind === 'equipe_texto') return 'Recibo enviado pela equipe';
  if (source?.kind === 'equipe_disse') return 'A equipe confirmou na conversa';
  return source?.by ? `Marcado por ${source.by}` : 'Marcado no hub';
};

export const logText = line => {
  const stage = STAGE_META[line?.stage]?.long || 'Parcela';
  const amount = line?.amount == null ? '' : formatBRL(Math.abs(line.amount));
  switch (line?.kind) {
    case 'total':
      return `Valor total: de ${formatBRL(line.from)} para ${amount}${line.reason ? ` (${line.reason})` : ''}`;
    case 'pago':
      return `${stage} marcada como paga${amount ? `, ${amount}` : ''}`;
    case 'desfeito':
      return `${stage} voltou para pendente`;
    case 'parcial':
      return `${stage}: recebido ${amount} até agora`;
    case 'ajuste':
      if (!line.amount) return `${stage}: ajuste removido`;
      return `${stage}: ${line.amount < 0 ? 'desconto' : 'acréscimo'} de ${amount}${line.reason ? ` (${line.reason})` : ''}`;
    case 'conferir':
      return `${stage}: ${reviewText(line)}`;
    case 'promessa':
      return `${stage}: cliente combinou pagar${line.when ? ` em ${shortDay(line.when)}` : ''}`;
    case 'descartado':
      return `${stage}: aviso descartado`;
    default:
      return stage;
  }
};

// One Financeiro window for the whole chat, like the map window.
export const paymentWindow = reactive({
  open: false,
  minimized: false,
  view: 'client',
  contactId: null,
  conversationId: null,
  freightId: null,
});

export const openPayments = ({
  contactId = null,
  conversationId = null,
  freightId = null,
} = {}) => {
  if (!may('payments')) {
    useAlert('Os pagamentos não estão liberados para você.');
    return;
  }
  Object.assign(paymentWindow, {
    open: true,
    minimized: false,
    view: contactId ? 'client' : 'all',
    contactId,
    conversationId,
    freightId,
  });
};

export const closePayments = () => {
  paymentWindow.open = false;
  paymentWindow.minimized = false;
};

const GROUPS = [
  { key: 'refund', title: 'Falta devolver' },
  { key: 'review', title: 'Conferir' },
  { key: 'late', title: 'Atrasados' },
  { key: 'today', title: 'Vencem hoje' },
  { key: 'waiting', title: 'Próximos' },
  { key: 'none', title: 'Sem contrato assinado' },
  { key: 'paid', title: 'Tudo pago' },
  { key: 'canceled', title: 'Desistiram' },
];

const groupOf = (view, canceled) => {
  if (canceled)
    return canceled.cancellation?.money === 'refund' &&
      !canceled.cancellation.refunded_on
      ? 'refund'
      : 'canceled';
  if (!view) return 'none';
  if (!view.next) return 'paid';
  if (view.review) return 'review';
  return ['late', 'today'].includes(view.next.status)
    ? view.next.status
    : 'waiting';
};

// The closed clients grouped by what they need from the team.
export const groupOverview = (items, now = new Date()) => {
  const rows = list(items).map(item => {
    const freights = list(item.contact?.custom_attributes?.rotta_hub?.freights);
    const freight = currentPaymentFreight(freights);
    const view = paymentView(item.contact, freight, now, item.pickup);
    // Another move of the same client counts before the one given up.
    const canceled = freights.some(other => other.status !== 'canceled')
      ? null
      : freights.find(other => other.status === 'canceled') || null;
    return { ...item, view, canceled, group: groupOf(view, canceled) };
  });
  const byDue = (left, right) =>
    String(left.view?.next?.dueDay || '9').localeCompare(
      String(right.view?.next?.dueDay || '9')
    );
  return GROUPS.map(group => {
    const found = rows.filter(row => row.group === group.key).sort(byDue);
    return {
      ...group,
      rows: found,
      amount: cents(
        found.reduce(
          (sum, row) =>
            sum +
            (row.group === 'refund'
              ? Number(row.canceled.cancellation.amount) || 0
              : row.view?.next?.remaining || 0),
          0
        )
      ),
    };
  }).filter(group => group.rows.length);
};
