import { reactive } from 'vue';
import { formatBRL } from './rottaPayments';

// "Cliente desistiu". The hub decides and keeps it (RottaHub::Cancellation);
// here is what the window says and the message that is left ready.
export const CANCEL_REASONS = [
  { key: 'desistiu', name: 'Desistiu da mudança' },
  { key: 'outra_empresa', name: 'Fechou com outra empresa' },
  { key: 'preco', name: 'Achou caro' },
  { key: 'data', name: 'A data não deu certo' },
  { key: 'sem_resposta', name: 'Parou de responder' },
  { key: 'empresa', name: 'Nós não vamos conseguir atender' },
  { key: 'outro', name: 'Outro motivo' },
];

const dayText = value => {
  const [, year, month, day] =
    String(value || '').match(/^(\d{4})-(\d{2})-(\d{2})/) || [];
  return day ? `${day}/${month}/${year}` : '';
};
export const brazilToday = () =>
  new Intl.DateTimeFormat('en-CA', { timeZone: 'America/Sao_Paulo' }).format(
    new Date()
  );

export const canceledView = freight => {
  const data = freight?.cancellation;
  if (freight?.status !== 'canceled' || !data) return null;
  const amount = Number(data.amount) || 0;
  const reason =
    CANCEL_REASONS.find(item => item.key === data.reason)?.name ||
    'Outro motivo';
  const at = data.at ? new Date(data.at) : null;
  const toRefund = data.money === 'refund' && !data.refunded_on;
  let money = 'O cliente não tinha pago nada.';
  if (data.money === 'keep') money = `${formatBRL(amount)} fica com a empresa.`;
  if (data.money === 'refund')
    money = toRefund
      ? `Falta devolver ${formatBRL(amount)}.`
      : `${formatBRL(amount)} devolvido em ${dayText(data.refunded_on)}.`;
  return {
    reason,
    detail: data.detail || '',
    by: data.by || '',
    on:
      at && !Number.isNaN(at.getTime())
        ? at.toLocaleDateString('pt-BR', { timeZone: 'America/Sao_Paulo' })
        : '',
    amount,
    choice: data.money || null,
    toRefund,
    refundedOn: data.refunded_on || '',
    money,
  };
};

// Written for the client; it goes to the message field and nobody sends it
// but the agent.
export const cancelMessage = (freight, firstName = '') => {
  const view = canceledView(freight);
  if (!view) return '';
  const hello = firstName ? `Oi, ${firstName}!` : 'Oi!';
  const byCompany = freight.cancellation.reason === 'empresa';
  const start = byCompany
    ? `${hello} Infelizmente a gente não vai conseguir fazer a sua mudança e precisou cancelar por aqui. Desculpa pelo transtorno.`
    : `${hello} Cancelei a sua mudança por aqui, tá?`;
  const back = byCompany
    ? ''
    : 'Se mudar de ideia ou precisar de outro transporte, é só me chamar.';
  if (view.choice === 'refund') {
    const pay = view.toRefund
      ? `Vamos te devolver os *${formatBRL(view.amount)}* que você pagou. Me passa a chave Pix e o nome de quem vai receber, por favor?`
      : `A devolução dos *${formatBRL(view.amount)}* já foi feita. Confere aí pra mim se caiu certinho?`;
    return `${start}\n\n${pay}`;
  }
  if (view.choice === 'keep') {
    return [
      start,
      `Sobre os *${formatBRL(view.amount)}* que você pagou, esse valor fica com a empresa por causa do cancelamento, como está na cláusula 8 do contrato.`,
      back,
    ]
      .filter(Boolean)
      .join('\n\n');
  }
  return [start, back || 'Você não precisa fazer mais nada.']
    .filter(Boolean)
    .join('\n\n');
};

export const cancelDialog = reactive({
  open: false,
  contactId: null,
  contact: null,
  conversationId: null,
  freightId: '',
  request: 0,
});

export const openCancelDialog = ({
  contact = null,
  contactId = contact?.id,
  conversationId = null,
  freightId = '',
} = {}) => {
  if (!contactId || !freightId) return;
  Object.assign(cancelDialog, {
    open: true,
    contactId,
    contact,
    conversationId,
    freightId,
    request: cancelDialog.request + 1,
  });
};
export const closeCancelDialog = () => {
  cancelDialog.open = false;
};
