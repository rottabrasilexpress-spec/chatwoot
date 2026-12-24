// "Mudança futura": words and dates of the queue that waits for the client's
// move. The plan mirrors the one of n8n ("Rotta Chatwoot — Mudança futura"):
// a message about 45 days before the move and another about 20 days before.
export const FUTURE_LABEL = 'mudanca-futura';

const MONTHS = [
  'janeiro',
  'fevereiro',
  'março',
  'abril',
  'maio',
  'junho',
  'julho',
  'agosto',
  'setembro',
  'outubro',
  'novembro',
  'dezembro',
];
const DAY_MS = 86400000;
const FIRST_MARK = 45;
const SECOND_MARK = 20;
const SOONEST = 3;
const ASK_AFTER = 30;

const time = iso => Date.parse(`${iso}T00:00:00Z`);
const monthOf = iso => Number(iso.slice(5, 7)) - 1;
const fold = value =>
  String(value || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase();

export const addDays = (iso, days) =>
  new Date(time(iso) + days * DAY_MS).toISOString().slice(0, 10);
export const daysBetween = (from, to) =>
  Math.round((time(to) - time(from)) / DAY_MS);

export const isDay = value =>
  /^20\d\d-\d\d-\d\d$/.test(value || '') &&
  !Number.isNaN(time(value)) &&
  addDays(value, 0) === value;

export const shortDay = iso =>
  isDay(iso) ? `${iso.slice(8, 10)}/${iso.slice(5, 7)}` : '';

// The day a message leaves, in Brazil.
export const dayOf = value => {
  const date = new Date(value || '');
  if (Number.isNaN(date.getTime())) return '';
  return new Intl.DateTimeFormat('en-CA', {
    timeZone: 'America/Sao_Paulo',
  }).format(date);
};

export const monthChoices = today => {
  const [year, month] = today.split('-').map(Number);
  return Array.from({ length: 12 }, (_, index) => {
    const date = new Date(Date.UTC(year, month - 1 + index, 1));
    const value = date.toISOString().slice(0, 10);
    return { value, name: MONTHS[monthOf(value)], year: value.slice(0, 4) };
  });
};

// When the messages would leave, for the preview of the window.
export const futurePlan = ({ date, precision }, today) => {
  if (precision === 'none' || !isDay(date))
    return [{ kind: 'ask', day: addDays(today, ASK_AFTER) }];
  const move = date < today ? today : date;
  const soonest = addDays(today, SOONEST);
  const marks = [FIRST_MARK, SECOND_MARK]
    .map(days => addDays(move, -days))
    .filter(day => day >= soonest);
  if (!marks.length) {
    const late = addDays(move, -10) > soonest ? addDays(move, -10) : soonest;
    if (daysBetween(late, move) >= 2) marks.push(late);
  }
  return [
    ...marks.map(day => ({ kind: 'touch', day })),
    { kind: 'move', day: move },
  ];
};

export const moveTitle = ({ date, precision } = {}) => {
  if (!isDay(date) || precision === 'none') return 'Ainda sem data';
  const month = MONTHS[monthOf(date)];
  const year = date.slice(0, 4);
  return precision === 'day'
    ? `${Number(date.slice(8, 10))} de ${month} de ${year}`
    : `${month[0].toUpperCase()}${month.slice(1)} de ${year}`;
};

// What goes on the calendar leaf.
export const moveLeaf = ({ date, precision } = {}) => {
  if (!isDay(date) || precision === 'none') return { top: 'Data', main: '?' };
  const month = MONTHS[monthOf(date)].slice(0, 3);
  return precision === 'day'
    ? { top: month, main: String(Number(date.slice(8, 10))) }
    : { top: date.slice(0, 4), main: month };
};

export const distance = (date, today, precision = 'day') => {
  if (!isDay(date)) return '';
  const days = daysBetween(today, date);
  if (days < 0) return 'já passou';
  if (days === 0) return precision === 'month' ? 'é este mês' : 'é hoje';
  if (days === 1) return 'falta 1 dia';
  if (days < 21) return `faltam ${days} dias`;
  if (days < 70) return `faltam ${Math.round(days / 7)} semanas`;
  return `faltam ${Math.round(days / 30)} meses`;
};

// Why this date: who said it.
export const moveReason = row => {
  const said = String(row?.said || '').trim();
  if (row?.source === 'person')
    return row.updated_by && row.updated_by !== 'automático'
      ? `Marcada por ${row.updated_by}`
      : 'Marcada pela equipe';
  if (!said) return 'O cliente ainda não disse quando vai ser.';
  return row.source === 'client'
    ? `O cliente disse “${said}”`
    : `No orçamento está “${said}”`;
};

// What happens next, in one sentence. tone: calm | wait | problem
export const nextStep = (row, today) => {
  if (!row || row.status === 'waiting')
    return {
      tone: 'calm',
      text: 'Entrando na fila. A data aparece em até 10 minutos.',
    };
  if (row.status === 'failed')
    return {
      tone: 'problem',
      text: row.error || 'A mensagem não saiu. Confira a conversa.',
    };
  if (['claimed', 'sending'].includes(row.status))
    return { tone: 'calm', text: 'A mensagem está saindo agora.' };
  const day = dayOf(row.next_at);
  const when = day === today ? 'hoje' : `em ${shortDay(day)}`;
  if (row.hold_reason === 'caio')
    return {
      tone: 'wait',
      text: 'Parada enquanto estiver com Caio Atenção. Volta sozinha 24 horas depois.',
    };
  if (row.hold_reason === 'kelvin')
    return {
      tone: 'wait',
      text: 'Parada enquanto estiver com a etiqueta Kelvin.',
    };
  if (row.error)
    return { tone: 'problem', text: `${row.error} Tento de novo ${when}.` };
  if (row.next_kind === 'ask')
    return { tone: 'calm', text: `Pergunto o mês da mudança ${when}.` };
  if (row.next_kind === 'close')
    return {
      tone: 'calm',
      text: `Sem mais mensagens. Se não responder, vai para Arquivado ${when}.`,
    };
  const talk = row.hold_reason === 'conversa' ? 'Ele falou há pouco. ' : '';
  return {
    tone: 'calm',
    text: `${talk}A próxima mensagem sai ${when} e oferece atualizar o orçamento.`,
  };
};

// The date already written in "Perfil da mudança", to open the window filled.
export const suggestMove = (text, today) => {
  const value = fold(text);
  const none = { date: '', precision: 'none' };
  if (!value) return none;
  const refYear = Number(today.slice(0, 4));
  const make = (day, month, year, precision) => {
    const iso = guess =>
      `${guess}-${String(month).padStart(2, '0')}-${String(day).padStart(2, '0')}`;
    const full = year < 100 ? 2000 + year : year;
    let date = iso(year ? full : refYear);
    if (!isDay(date)) return none;
    const passed =
      precision === 'month'
        ? date.slice(0, 7) < today.slice(0, 7)
        : date < today;
    if (passed && !year) date = iso(refYear + 1);
    return passed && year ? none : { date, precision };
  };
  const day = value.match(
    /(?<![\d/])(\d{1,2})\/(\d{1,2})(?:\/(\d{4}|\d{2}))?(?![\d/])/
  );
  if (day) return make(+day[1], +day[2], +(day[3] || 0), 'day');
  const month = MONTHS.findIndex(name =>
    new RegExp(`\\b${fold(name)}\\b`).test(value)
  );
  if (month < 0) return none;
  return make(1, month + 1, +(value.match(/20\d\d/)?.[0] || 0), 'month');
};
