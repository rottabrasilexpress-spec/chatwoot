// The lines the company writes in the timeline (RottaHub::Notes, NewMove,
// PickupFollower, PaymentWatch, Calendar::DateChange, DivergenceCheck) turned
// into what their card shows. The saved text is enough: older lines have no
// `rotta_hub` data. Anything not recognised keeps its own words, and the
// ordinary Chatwoot activities return an empty list.

const PREFIX = /^(?:Hub Rotta|Calendário)\s*·\s*/;
const DAY = '(\\d{2}/\\d{2}/\\d{4}(?: a \\d{2}/\\d{2}/\\d{4})?)';

const DOCS = [
  { key: 'contract', test: /contrato/i, name: 'Contrato', o: 'o' },
  { key: 'inventory', test: /invent[aá]rio/i, name: 'Inventário', o: 'o' },
  {
    key: 'service_order',
    test: /ordem de serviço/i,
    name: 'Ordem de serviço',
    o: 'a',
  },
];

const PAID_STAGES = [
  { key: 'sinal', test: /^sinal/i, name: 'Sinal', o: 'o' },
  {
    key: 'coleta',
    test: /^parcela da coleta/i,
    name: 'Parcela da coleta',
    o: 'a',
  },
  {
    key: 'entrega',
    test: /^parcela da entrega/i,
    name: 'Parcela da entrega',
    o: 'a',
  },
];

const REVIEW = {
  agendado: 'O Pix está agendado e ainda não caiu',
  sem_valor: 'Chegou um comprovante, mas o valor não dá para ler',
  sem_recebedor: 'O comprovante não mostra para quem foi',
  sem_data: 'O comprovante não mostra a data',
  data_futura: 'O comprovante tem uma data que ainda não chegou',
  acima_do_total: 'O valor não combina com as parcelas em aberto',
  cliente_disse: 'O cliente disse que pagou, mas falta o comprovante',
  nao_caiu: 'A equipe avisou que ainda não caiu',
  dois_fretes: 'O cliente tem dois fretes em aberto: veja de qual é',
  anterior_aberta: 'A parcela seguinte já foi paga e esta continua aberta',
  valor_diferente: 'O total cobrado na conversa é diferente do contrato',
  outro_recebedor: 'O pagamento foi para outra pessoa',
};

// done: concluded or money in; wait: a person has to act; stop: a problem;
// off: no longer counts; info: only a fact.
export const TONES = {
  sent: 'wait',
  viewed: 'wait',
  partial: 'wait',
  signed: 'done',
  refused: 'stop',
  expired: 'stop',
  failed: 'stop',
  canceled: 'off',
  paid: 'done',
  reopened: 'wait',
  review: 'wait',
  total: 'info',
  changed: 'info',
  happened: 'done',
  missing: 'wait',
};

const lower = text => text.charAt(0).toLocaleLowerCase('pt-BR') + text.slice(1);
const upper = text => text.charAt(0).toLocaleUpperCase('pt-BR') + text.slice(1);
const card = (subject, state, title, rest = {}) => ({
  subject,
  state,
  tone: TONES[state] || 'info',
  title,
  ...rest,
});

const moment = value => {
  const date = new Date(value || '');
  if (Number.isNaN(date.getTime())) return null;
  const parts = new Intl.DateTimeFormat('pt-BR', {
    timeZone: 'America/Sao_Paulo',
    day: '2-digit',
    month: '2-digit',
    hour: '2-digit',
    minute: '2-digit',
  }).formatToParts(date);
  const get = type => parts.find(part => part.type === type)?.value;
  return {
    day: `${get('day')}/${get('month')}`,
    time: `${get('hour')}:${get('minute')}`,
  };
};

const money = value =>
  Number(value) > 0
    ? `R$ ${Number(value).toLocaleString('pt-BR', { minimumFractionDigits: 2, maximumFractionDigits: 2 })}`
    : '';

const SIGNERS = {
  contract: ['customer'],
  service_order: ['driver'],
  inventory: ['customer', 'driver'],
};
const ROLES = { customer: 'o cliente', driver: 'o motorista' };
const both = roles => roles.map(role => ROLES[role]).join(' e ');

const documentState = text => {
  if (/\bassinad[oa]\b/i.test(text)) return 'signed';
  if (/\bassinou\b/i.test(text)) return 'partial';
  if (/\b(?:re)?enviad[oa] para assinatura/i.test(text)) return 'sent';
  if (/\bexpirou\b/i.test(text)) return 'expired';
  if (/\brecusad[oa]\b/i.test(text)) return 'refused';
  if (/\bcancelad[oa]\b/i.test(text)) return 'canceled';
  if (/^falha ao enviar/i.test(text)) return 'failed';
  return '';
};

const signedDetail = (doc, signers) => {
  const last = signers
    .filter(signer => signer.status === 'signed')
    .map(signer => signer.signed_at || signer.signedAt)
    .filter(Boolean)
    .sort()
    .pop();
  const at = moment(last);
  const who = upper(both(SIGNERS[doc.key]));
  const verb = SIGNERS[doc.key].length > 1 ? 'assinaram' : 'assinou';
  if (!at) return `${who} ${verb}`;
  return SIGNERS[doc.key].length > 1
    ? `${who} ${verb}. Terminou em ${at.day} às ${at.time}`
    : `${who} ${verb} em ${at.day} às ${at.time}`;
};

const documentCard = (text, note, opened) => {
  const doc =
    DOCS.find(item => item.key === note.doc) ||
    DOCS.find(item => item.test.test(text));
  if (doc && /voltou a esperar a assinatura/i.test(text)) {
    return card(doc.key, 'sent', `${doc.name} sem assinatura de novo`, {
      detail: 'Alguém tirou a marca de assinado',
    });
  }
  let state = doc && documentState(text);
  if (!state) return null;

  const signers = Array.isArray(note.signers) ? note.signers : [];
  const deadline = moment(note.deadlineAt || note.deadline_at);
  const until = deadline ? `, até ${deadline.day}` : '';
  const name = doc.name;
  const thing = lower(name);
  // "Contrato enviado" says who it waits for; once the link was opened, that.
  if (state === 'sent' && (note.state === 'viewed' || opened)) state = 'viewed';
  const again = /reenviad/i.test(text);
  const sentTitle = `${name} ${again ? 'reenviad' : 'enviad'}${doc.o} para assinar`;
  const waits =
    doc.key === 'inventory'
      ? 'Falta o cliente e o motorista assinarem'
      : `Falta ${both(SIGNERS[doc.key])} assinar`;

  if (state === 'partial') {
    const [, first] = text.match(/:\s*(cliente|motorista)/i) || [];
    const driver = /motorista/i.test(first || '');
    return card(
      doc.key,
      state,
      `${driver ? 'Motorista' : 'Cliente'} assinou ${doc.o} ${thing}`,
      { detail: `Falta ${driver ? 'o cliente' : 'o motorista'}${until}` }
    );
  }

  // Signed by GOV.BR or on paper, as somebody of the team said.
  const [, way, who] =
    text.match(
      /fora da ClickSign \(([^)]+)\)(?:, marcado por (.+?))?(?: · |$)/i
    ) || [];
  if (state === 'signed' && way) {
    const how = { 'GOV.BR': 'Pelo GOV.BR', papel: 'No papel' }[way];
    return card(doc.key, state, `${name} assinad${doc.o}`, {
      detail: `${how || 'Fora da ClickSign'}. Marcado por ${who || 'alguém da equipe'}`,
    });
  }

  const by = /recusad[oa] pelo (cliente|motorista)/i.exec(text)?.[1];
  const cards = {
    sent: [sentTitle, `${waits}${until}`],
    viewed: [sentTitle, `O link já foi aberto. ${waits}${until}`],
    signed: [`${name} assinad${doc.o}`, signedDetail(doc, signers)],
    refused: [
      `${name} recusad${doc.o}`,
      `${by ? `O ${by} recusou` : 'Recusaram'} a assinatura`,
    ],
    expired: [
      `O prazo d${doc.o} ${thing} acabou`,
      'Faltou assinatura. É preciso enviar de novo',
    ],
    canceled: [`${name} cancelad${doc.o}`, 'Este envio não vale mais'],
    failed: [
      `${name} não foi enviad${doc.o}`,
      'Aconteceu uma falha no envio. Tente de novo',
    ],
  };
  const [title, detail] = cards[state];
  return card(doc.key, state, title, { detail });
};

const sourceDetail = text => {
  const how = text.split(' · ')[2] || '';
  if (/comprovante/i.test(how)) return 'Comprovante lido pela IA';
  if (/agradeceu|confirmou/i.test(how)) {
    return 'A equipe confirmou na conversa';
  }
  const by = /marcado por (.+)/i.exec(how)?.[1];
  return by ? `Marcado por ${by}` : 'Marcado pela equipe';
};

const paymentCard = (text, note) => {
  const total = /^Valor do frete mudou: de (R\$ [\d.,]+) para (R\$ [\d.,]+)/i;
  const [, before, now] = text.match(total) || [];
  if (now) {
    return card('payment', 'total', 'Valor do frete mudou', {
      detail: `Antes era ${before}`,
      amount: now,
    });
  }

  const stage = PAID_STAGES.find(item => item.test.test(text));
  if (!stage) return null;
  const amount = /R\$ [\d.,]*\d/.exec(text)?.[0] || money(note.amount);
  // Part of the parcel: "entraram R$ 2.000,00, faltam R$ 900,00"
  const [, missing] =
    text.match(/entraram R\$ [\d.,]*\d, faltam (R\$ [\d.,]*\d)/i) || [];
  if (missing) {
    const by = /marcado por (.+)$/i.exec(text)?.[1];
    const how = /comprovante/i.test(text)
      ? 'Comprovante lido pela IA'
      : 'A equipe confirmou na conversa';
    return card('payment', 'partial', `${stage.name} pag${stage.o} parcial`, {
      detail: by ? `Marcado por ${by}` : how,
      missing,
      amount,
    });
  }
  if (/voltou para pendente/i.test(text)) {
    return card('payment', 'reopened', `${stage.name} em aberto de novo`, {
      detail: 'Alguém tirou a marca de pago',
      amount,
    });
  }
  if (/a conferir/i.test(text)) {
    return card('payment', 'review', `${stage.name} a conferir`, {
      detail: REVIEW[note.reason] || 'Veja se o pagamento caiu',
      amount,
    });
  }
  if (/\bpag[oa]\b/i.test(text)) {
    const paid = stage.o === 'a' ? 'recebida' : 'recebido';
    return card('payment', 'paid', `${stage.name} ${paid}`, {
      detail: sourceDetail(text),
      amount,
    });
  }
  return null;
};

const REASON = / · a IA (ouviu no áudio|leu na conversa)([^:]*): “(.+)”$/;

const dateCards = text => {
  const [whole, how, who, quote] = text.match(REASON) || [];
  const facts = (whole ? text.slice(0, -whole.length) : text).split(' · ');
  const changed = new RegExp(
    `^(Coleta|Entrega) agora em ${DAY}(?: \\(antes ${DAY}\\))?$`
  );
  const done = new RegExp(
    `^(Coleta|Entrega) feita em ${DAY}(?: \\(no calendário estava ${DAY}\\))?$`
  );
  const cards = facts.map(fact => {
    const [, name, none] = fact.match(/^(Coleta|Entrega) (sem data)$/) || [];
    const [, moved, day, old] = fact.match(changed) || [];
    const [, made, on, planned] = fact.match(done) || [];
    const kind = name || moved || made;
    if (!kind) return null;
    const subject = kind === 'Coleta' ? 'pickup' : 'delivery';
    if (none) {
      return card(subject, 'missing', `${kind} sem data`, {
        detail: 'Falta marcar o dia',
      });
    }
    if (made) {
      return card(subject, 'happened', `${kind} feita em ${on}`, {
        day: on,
        detail: planned ? `Estava marcada para ${planned}` : '',
      });
    }
    const title = `${kind} ${old ? 'mudou para' : 'marcada para'} ${day}`;
    return card(subject, 'changed', title, {
      day,
      detail: old ? `Antes era ${old}` : '',
    });
  });
  if (cards.some(item => !item)) return null;
  if (quote) {
    // ", de Fulano" / ", do cliente"
    const from = who.replace(/^,\s*/, ' ');
    cards[cards.length - 1].quote =
      `A IA ${how === 'leu na conversa' ? 'leu' : 'ouviu no áudio'}${from}: “${quote}”`;
  }
  return cards;
};

const moveCard = text => {
  const by = / por (.+?)(?: para fazer de novo)?\.(?:\s|$)/.exec(text)?.[1];
  const who = by ? `Por ${by}` : '';
  if (/^Novo transporte começado/i.test(text)) {
    return card('move', 'changed', 'Novo transporte começado', {
      detail: [who, 'O anterior continua guardado'].filter(Boolean).join('. '),
    });
  }
  if (/^Novo transporte desfeito/i.test(text)) {
    return card('move', 'canceled', 'Novo transporte desfeito', {
      detail: [who, 'Voltou a valer o anterior'].filter(Boolean).join('. '),
    });
  }
  if (/^Cliente desistiu/i.test(text)) {
    const [, ...rest] = text.split(' · ');
    return card('move', 'canceled', 'Cliente desistiu da mudança', {
      detail: rest.map(upper).join('. '),
    });
  }
  if (/^Frete reativado/i.test(text)) {
    return card('move', 'happened', 'Frete reativado', {
      detail: 'A mudança voltou a valer',
    });
  }
  if (/^Documentos arquivados/i.test(text)) {
    return card('redo', 'canceled', 'Documentos guardados para refazer', {
      detail: [who, 'Os anteriores não valem mais'].filter(Boolean).join('. '),
    });
  }
  if (/^Motorista atualizado/i.test(text)) {
    return card('driver', 'changed', 'Motorista atualizado', {
      detail: 'A ordem de serviço foi para outro número',
    });
  }
  return null;
};

const guardCard = text => {
  const [head, ...rest] = text.split(' · ');
  const detail = upper(rest.join(' · ')).replace('” × ', '”, mas ');
  if (/Trava corrigiu a resposta da Isabela/i.test(head)) {
    return card('guard', 'happened', 'Resposta da Isabela corrigida', {
      detail,
    });
  }
  const [, who] =
    head.match(/^\S*\s*(.+) enviou mesmo com o alerta da trava/i) || [];
  return (
    who &&
    card('guard', 'review', `${who} enviou mesmo com o alerta`, { detail })
  );
};

const missingDate = text => {
  const [, verb] =
    text.match(/^Contrato (assinado|enviado) sem data de coleta/i) || [];
  return (
    verb &&
    card('pickup', 'missing', 'Falta a data da coleta', {
      detail: `O contrato foi ${verb.toLowerCase()} sem data. Informe em Clientes Fechados`,
    })
  );
};

const freightCode = content =>
  /( · frete (\S+))$/.exec(content) || ['', '', ''];

// The freight of the trail this line is about. Older lines only have its code,
// and only when there was more than one.
export const noteFreight = (content, note, freights = []) => {
  const id = note?.freightId || note?.freight_id;
  if (id) return freights.find(item => item.id === id) || null;
  const code = freightCode(String(content || '').trim())[2];
  if (code) return freights.find(item => item.code === code) || null;
  return freights.length === 1 ? freights[0] : null;
};

const STAGE_KEYS = { sinal: /^sinal/i, coleta: /coleta/i, entrega: /entrega/i };
const SENT_SLACK = 10 * 60 * 1000;

// What the line asked for was already settled later: "falta assinar" on a
// contract signed since then would mislead whoever scrolls up.
export const noteIsPast = (item, { freight, note, createdAt } = {}) => {
  if (item.subject === 'payment') {
    if (!['reopened', 'review', 'partial'].includes(item.state)) return false;
    const key =
      note?.stage ||
      Object.keys(STAGE_KEYS).find(name => STAGE_KEYS[name].test(item.title));
    return Boolean(
      freight?.payments?.stages?.find(stage => stage.key === key)?.paid
    );
  }
  const doc = freight?.docs?.[item.subject];
  if (!doc?.state || ['signed', 'canceled'].includes(item.state)) return false;
  const envelope = note?.envelopeId || note?.envelope_id;
  if (envelope && doc.envelope_id && envelope !== doc.envelope_id) return true;
  const sentAt = Date.parse(doc.sent_at || '');
  if (createdAt && sentAt && createdAt * 1000 < sentAt - SENT_SLACK)
    return true;
  if (['sent', 'viewed'].includes(item.state)) {
    return !['sending', 'sent', 'viewed'].includes(doc.state);
  }
  return doc.state !== item.state;
};

/**
 * The cards of one activity line, or [] for the ordinary ones.
 * opened: the client already opened the link of this same document.
 */
export const readTimelineNote = (content, attributes = {}, opened = false) => {
  const raw = String(content || '').trim();
  const note = attributes?.rottaHub || attributes?.rotta_hub || null;
  if (attributes?.rottaDivergence || attributes?.rotta_divergence) {
    const guard = guardCard(raw);
    return guard ? [guard] : [];
  }
  if (!note && !PREFIX.test(raw)) {
    const single =
      missingDate(raw) || (/\btrava\b/i.test(raw) && guardCard(raw));
    return single ? [single] : [];
  }

  // "· frete RB-1" when the client has more than one.
  const [, suffix, code] = freightCode(raw);
  const text = raw
    .slice(0, raw.length - suffix.length)
    .replace(PREFIX, '')
    .trim();
  const data = note || {};
  const cards = dateCards(text) || [
    moveCard(text) ||
      paymentCard(text, data) ||
      documentCard(text, data, opened) ||
      card('other', 'changed', text.replace(/ no hub\b/i, '') || raw),
  ];
  return code ? cards.map(item => ({ ...item, freightCode: code })) : cards;
};

// "12/01/2027 a 14/01/2027" -> { number: '12', month: 'jan' }
const MONTHS = 'jan fev mar abr mai jun jul ago set out nov dez'.split(' ');
export const calendarLeaf = day => {
  const [, number, month] = String(day || '').match(/^(\d{2})\/(\d{2})/) || [];
  return number ? { number, month: MONTHS[Number(month) - 1] || '' } : null;
};
