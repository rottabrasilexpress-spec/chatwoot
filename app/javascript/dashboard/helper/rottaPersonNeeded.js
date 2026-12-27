import { hasCaioLabel } from 'dashboard/helper/rottaArchiveRecovery';

// "Precisa de uma pessoa": a client in Caio Atenção whom nobody of the team
// answered yet. The server keeps it in
// additional_attributes.rotta_caio_attention (Rotta::PersonNeeded) and ends it
// with the first real answer; opening or reading the conversation changes nothing.
export const PERSON_KEY = 'rotta_caio_attention';
// The screen hides the notice as soon as the answer leaves; past this, only what
// the server saved counts.
export const JUST_ANSWERED_MS = 60000;

const SHORT = {
  quer_fechar: 'Quer fechar',
  quer_fechar_com_empecilho: 'Quer fechar, mas tem um porém',
  documento: 'Enviou um documento',
  comprovante: 'Enviou um comprovante',
  pediu_atendente: 'Pediu para falar com alguém',
  pagamento: 'Falou de pagamento',
  contrato: 'Falou do contrato',
  reclamacao: 'Reclamou ou cobrou',
  negociacao: 'Quer negociar o valor',
  revisao_orcamento: 'Quer ajustar o orçamento',
  interesse: 'Gostou do orçamento',
  aceite: 'Aceitou a proposta',
  duvida_comercial: 'Tem dúvida sobre o orçamento',
  remarcacao: 'Quer mudar a data',
  audio: 'Mandou um áudio',
  sem_resposta: 'Perguntou e ficou sem resposta',
  retorno_arquivado: 'Voltou depois de arquivado',
};

export const firstNameOf = name => {
  const first = String(name || '')
    .trim()
    .split(/\s+/)[0];
  return /\p{L}{2}/u.test(first || '') ? first : '';
};

// A WhatsApp reply arrives as "> citação --- **Reply:** resposta".
const quoteOf = text =>
  String(text || '')
    .split(/\*\*Reply:\*\*/)
    .pop()
    .replace(/^[\s>-]+/, '')
    .replace(/[*_~]/g, '')
    .replace(/\s+/g, ' ')
    .trim();

// null when nobody is waiting. `why` is empty when the label was put by hand.
export const personNeeded = conversation => {
  if (!hasCaioLabel(conversation?.labels)) return null;
  const info = conversation.additional_attributes?.[PERSON_KEY] || {};
  if (info.answered) return null;
  const why =
    SHORT[info.category] ||
    (['ia', 'vinculo'].includes(info.category) && info.reason) ||
    '';
  return {
    why,
    quote: quoteOf(info.excerpt),
    messageId: Number(info.message_id) || null,
    since: Date.parse(info.applied_at) || 0,
  };
};

// Isabela writes through the same user as the team: how the message left
// WhatsApp tells them apart.
const byTeam = message => {
  const from = message.content_attributes || {};
  if (from.uazapi_track_source)
    return from.uazapi_track_source === 'chatwoot-human';
  return from.uazapi_from_me === true && !from.uazapi_was_sent_by_api;
};

// "Oi, bom dia! Só um momento, já verifico": nothing was answered yet. The same
// rule as HOLD in Rotta::PersonNeeded.
const HOLD =
  /^(?:(?:oi+|ola|opa|bom dia|boa (?:tarde|noite)|tudo bem|ok|certo|entendi|perfeito|combinado|obrigad[oa]|por favor|(?:so |me da |so me da )?(?:um|1) (?:momento|momentinho|minuto|minutinho|instante|segundo)(?: por favor)?|aguarde|aguarda|(?:ja|vou) (?:te |lhe )?(?:respondo|retorno|verifico|verificar|conferir|ver|confirmar|falo|chamo|retornar)(?: (?:aqui|isso|certinho|pra voce|para voce|ja|agora))*) ?)+$/;
const SHORT_TEXT = 90;
const plainOf = text =>
  String(text || '')
    .normalize('NFD')
    .replace(/\p{M}/gu, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, ' ')
    .trim();

export const isHold = (text, name = '') => {
  const [first] = plainOf(name).split(' ');
  const plain = plainOf(quoteOf(text))
    .split(' ')
    .filter(word => word !== first)
    .join(' ');
  return !plain || (plain.length <= SHORT_TEXT && HOLD.test(plain));
};

// Somebody of the team has just answered: the notice leaves the screen before the
// server says so.
export const justAnswered = (person, messages, name, now = Date.now()) =>
  (messages || []).some(
    message =>
      message.message_type === 1 &&
      !message.private &&
      message.status !== 'failed' &&
      typeof message.id === 'number' &&
      message.id > (person.messageId || 0) &&
      message.created_at * 1000 >= person.since - 1000 &&
      now - message.created_at * 1000 < JUST_ANSWERED_MS &&
      byTeam(message) &&
      (message.attachments?.length > 0 || !isHold(message.content, name))
  );

// What the card of the list and the conversation show.
export const waitingPerson = (conversation, now = Date.now()) => {
  const person = personNeeded(conversation);
  const name = conversation?.meta?.sender?.name;
  return person && !justAnswered(person, conversation.messages, name, now)
    ? person
    : null;
};
