import { hasCaioLabel } from 'dashboard/helper/rottaArchiveRecovery';

// "Precisa de uma pessoa": a client in Caio Atenção whose reason nobody of the
// team answered yet. The server keeps it in
// additional_attributes.rotta_caio_attention (Rotta::PersonNeeded) and decides
// when it ends; opening or reading the conversation changes nothing.
export const PERSON_KEY = 'rotta_caio_attention';
// How long the server takes to read what the team has just written.
export const CHECKING_MS = 60000;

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
    asked: Number(info.asked) || 0,
    notYet: Number(info.not_yet) || 0,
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

const lastReply = (person, messages) =>
  [...(messages || [])]
    .reverse()
    .find(
      message =>
        message.message_type === 1 &&
        !message.private &&
        message.status !== 'failed' &&
        typeof message.id === 'number' &&
        byTeam(message)
    );

const clientWroteAfter = (messages, id) =>
  (messages || []).some(
    message => message.message_type === 0 && message.id > id
  );

// waiting: nobody answered. checking: somebody has just written. asking: the
// server read it and is not sure, so whoever is here says.
export const personPhase = (person, messages, now = Date.now()) => {
  const reply = lastReply(person, messages);
  const wroteAt = reply ? reply.created_at * 1000 : 0;
  const fresh =
    reply &&
    reply.id > Math.max(person.asked, person.messageId || 0) &&
    wroteAt >= person.since - 1000 &&
    now - wroteAt < CHECKING_MS;
  if (fresh) return 'checking';
  // The client wrote again: "a última mensagem" is not the team's anymore.
  if (clientWroteAfter(messages, person.asked)) return 'waiting';
  return person.asked > person.notYet ? 'asking' : 'waiting';
};
