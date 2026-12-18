// 18/12 (Kelvin): a conferência de divergência só roda quando o rascunho traz um
// fato que pode contradizer a conversa (data, dia, horário, valor, endereço,
// serviço, itens). Uma saudação ou um "ok" sai na hora, sem esperar a IA.
const FACT = new RegExp(
  [
    '\\b\\d{1,2}\\s*[/.-]\\s*\\d{1,2}\\b', // 20/12
    '\\bdia\\s+\\d{1,2}\\b',
    '\\b\\d{1,2}\\s*(h|hs|horas?)\\b',
    '\\b(segunda|ter[çc]a|quarta|quinta|sexta|s[áa]bado|domingo)\\b',
    '\\b(amanh[ãa]|depois de amanh[ãa]|semana que vem|pr[óo]xima semana)\\b',
    '\\b(janeiro|fevereiro|mar[çc]o|abril|maio|junho|julho|agosto|setembro|outubro|novembro|dezembro)\\b',
    'r\\$\\s*\\d',
    '\\b(valor|pre[çc]o|desconto|sinal|parcel)',
    '\\b(rua|avenida|av\\.|endere[çc]o|bairro|cep|apartamento|apto|andar)\\b',
    '\\b(coleta|coletar|entrega|entregar|retirada|chegada)\\b',
    '\\b(ajudantes?|montagem|desmontagem|montar|desmontar|embalagem|embalar)\\b',
    '\\b(caminh[ãa]o|ba[úu]|motorista)\\b',
  ].join('|'),
  'i'
);

export const MIN_DRAFT_LENGTH = 8;

export const shouldCheckDraft = text => {
  const draft = String(text || '').trim();
  return draft.length >= MIN_DRAFT_LENGTH && FACT.test(draft);
};

// A IA nunca segura o envio por mais que isso: passou do tempo, envia.
export const DIVERGENCE_TIMEOUT_MS = 8000;

export const withTimeout = (promise, ms = DIVERGENCE_TIMEOUT_MS) =>
  Promise.race([
    promise,
    new Promise((_, reject) => {
      setTimeout(() => reject(new Error('timeout')), ms);
    }),
  ]);
