// "Mesma mudança": one person asked for the quote, another came to close it.
// The server keeps the link on both contacts (Rotta::LinkedQuotes); the screen
// only reads it and turns it into words.
export const LINKED_KEY = 'rotta_linked_quotes';

const WHY = {
  nome: 'O nome que a pessoa disse não bate com o cadastro.',
  numero: 'O número informado é outro. O nome e a mudança batem.',
  data_errada: 'Acertou as cidades, mas errou o dia da coleta duas vezes.',
  contrato: 'O contrato desta mudança já está em andamento.',
  // On both sides, so it does not say which of the two asked for secrecy.
  reservado:
    'Abra as duas conversas antes de confirmar. Não conte nada a nenhuma das duas pessoas.',
  engano:
    'A pessoa chamada disse que é engano. O atendimento voltou para quem pediu.',
  negou: 'Quem pediu o orçamento escreveu que não conhece ou não autorizou.',
};

// The road of a link (Rotta::LinkedQuotes::Progress), in the words of the team.
const STEPS = {
  ligar: 'Conversas ligadas',
  orcamento: 'Orçamento e valor',
  perfil: 'Dados da mudança',
  leitura: 'Leitura das duas conversas',
  etiqueta: 'Etapa do atendimento',
  caio: 'Caio Atenção',
  chamada: 'Chamar no WhatsApp',
};
const HINTS = {
  orcamento: 'Levando o último orçamento',
  perfil: 'Levando rota, data, lista e ajudantes',
  leitura: 'A IA está lendo o que cada um falou',
  etiqueta: 'Vendo quem fica com a etapa',
  caio: 'Colocando no acompanhamento',
  chamada: 'A Isabela chama em cerca de 2 minutos',
};
const ENDED = ['done', 'skipped', 'failed'];
const hasEnded = steps =>
  Array.isArray(steps) &&
  steps.length > 0 &&
  steps.every(step => ENDED.includes(step.state));

export const roadOf = steps => {
  // The call may wait for the morning: it does not hold the rest.
  const isRunning = steps.some(
    step => step.key !== 'chamada' && !ENDED.includes(step.state)
  );
  const hasFailed = steps.some(step => step.state === 'failed');
  let title = 'Tudo vinculado';
  if (isRunning) title = 'Vinculando as conversas';
  else if (hasFailed) title = 'Faltou uma parte';
  return {
    title,
    isRunning,
    hasFailed,
    isSettled: hasEnded(steps) && !hasFailed,
    ended: steps.filter(step => ENDED.includes(step.state)).length,
    items: steps.map(step => ({
      key: step.key,
      state: step.state,
      name: STEPS[step.key] || step.key,
      text:
        step.detail ||
        (step.state === 'waiting' && step.key !== 'chamada'
          ? 'Na fila'
          : HINTS[step.key] || ''),
    })),
  };
};

export const linkMarks = contact => {
  const marks = contact?.custom_attributes?.[LINKED_KEY]?.links;
  return Array.isArray(marks) ? marks.filter(mark => mark?.contact_id) : [];
};

// Changes only when a link does, so the screens know when to ask again.
export const linkSignature = contact =>
  linkMarks(contact)
    .map(mark =>
      [
        mark.contact_id,
        mark.role,
        mark.state,
        mark.at,
        hasEnded(mark.steps?.filter(step => step.key !== 'chamada'))
          ? 'fim'
          : '',
      ].join(':')
    )
    .join('|');

export const isDoubt = link => link?.state !== 'confirmed';

const shortDay = iso => {
  const [, month, day] = String(iso || '').match(/^\d{4}-(\d\d)-(\d\d)/) || [];
  return day ? `${day}/${month}` : '';
};

const brl = value =>
  new Intl.NumberFormat('pt-BR', { style: 'currency', currency: 'BRL' })
    .format(value)
    .replace(/\s/g, ' ');

// Who asked for secrecy: since when, or null.
export const privateMark = contact => {
  const mark = contact?.custom_attributes?.[LINKED_KEY]?.private;
  return mark?.at ? { at: mark.at, day: shortDay(mark.at) } : null;
};

// What the other person did. The kinship is of whoever asked for the quote.
export const roleText = link => {
  if (link.role === 'quoted')
    return link.relation
      ? `Fez o orçamento (${link.relation})`
      : 'Fez o orçamento';
  if (link.source === 'passou_numero') return 'Continua esta mudança';
  return 'Veio falar desta mudança';
};

export const quoteText = move => {
  if (!move?.price) return '';
  const day = shortDay(move.sent_on);
  return [brl(move.price), day && `em ${day}`, move.expired && 'vencido']
    .filter(Boolean)
    .join(', ');
};

export const factsOf = link => {
  const move = link.move || {};
  return [
    { label: 'Etapa', value: link.stage },
    { label: 'Orçamento', value: quoteText(move) || 'Ainda sem valor' },
    { label: 'Rota', value: move.route },
    { label: 'Coleta', value: move.date },
    {
      label: 'Falta',
      value: move.finished ? '' : (move.lacking || []).join(', '),
    },
  ].filter(fact => fact.value);
};

export const noteOf = (link, firstName) => {
  if (isDoubt(link))
    return (
      WHY[link.why] || 'Confira se as duas pessoas tratam da mesma mudança.'
    );
  if (link.move?.finished) return 'Esta mudança já foi finalizada.';
  return link.role === 'quoted'
    ? `O contrato e os pagamentos ficam no atendimento de ${firstName}.`
    : 'O contrato e os pagamentos continuam neste atendimento.';
};

export const firstName = name =>
  String(name || '')
    .trim()
    .split(/\s+/)[0] || '';

// The line above the message field.
export const barText = link => {
  const who = firstName(link.name);
  if (isDoubt(link)) return `Pode ser a mesma mudança de ${who}`;
  if (link.role !== 'quoted')
    return link.source === 'passou_numero'
      ? `${who} continua esta mudança`
      : `${who} também fala desta mudança`;
  return `Mesma mudança que ${who} cotou${link.relation ? ` (${link.relation})` : ''}`;
};
