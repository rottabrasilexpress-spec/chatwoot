import { reactive } from 'vue';
import MessageFormatter from 'shared/helpers/MessageFormatter.js';

export const ACTION_ICONS = {
  etiquetas: 'i-lucide-tag',
  datas: 'i-lucide-calendar-days',
  mensagem: 'i-lucide-send',
  nota: 'i-lucide-sticky-note',
  status: 'i-lucide-circle-check',
  nome: 'i-lucide-user-round-pen',
  responsavel: 'i-lucide-user-round-check',
  ia: 'i-lucide-bot',
  perfil: 'i-lucide-clipboard-pen',
  pagamento: 'i-lucide-banknote',
  followup: 'i-lucide-alarm-clock',
  lembrete: 'i-lucide-signature',
  fixar: 'i-lucide-pin',
  abrir: 'i-lucide-app-window',
};
export const UNDOABLE = [
  'etiquetas',
  'datas',
  'status',
  'nome',
  'responsavel',
  'ia',
  'perfil',
  'pagamento',
  'fixar',
];

export const SHORTCUTS = [
  {
    key: 'resumo',
    icon: 'i-lucide-route',
    label: 'Resumo do frete',
    prompt:
      'Me manda um resumo deste frete para a equipe: origem, destino, coleta, cubagem, itens, serviços, acessos e valores.',
  },
  {
    key: 'orcamento',
    icon: 'i-lucide-receipt-text',
    label: 'Último orçamento',
    prompt:
      'Me manda o último orçamento deste cliente no formato do orçamento final, com tudo atualizado.',
  },
  {
    key: 'pendencias',
    icon: 'i-lucide-list-checks',
    label: 'O que falta',
    prompt:
      'O que ainda falta definir com este cliente para fechar? Diga só o que muda o valor, a data ou o contrato.',
  },
  {
    key: 'resposta',
    icon: 'i-lucide-message-circle-reply',
    label: 'Responder o cliente',
    prompt: 'Escreva a resposta para a última mensagem do cliente.',
  },
];

export const formatAnswer = content =>
  content ? new MessageFormatter(content).formattedMessage : '';

export const formatSeconds = value => {
  const total = Math.max(0, Math.round(Number(value) || 0));
  return `${Math.floor(total / 60)}:${String(total % 60).padStart(2, '0')}`;
};

// What the WhatsApp message will look like: bold, italics and line breaks.
// Returns pieces, never HTML.
export const whatsappPieces = text =>
  String(text || '')
    .split(/(\*[^*\n]+\*|_[^_\n]+_)/g)
    .filter(Boolean)
    .map(part => {
      if (/^\*[^*\n]+\*$/.test(part))
        return { bold: true, text: part.slice(1, -1) };
      if (/^_[^_\n]+_$/.test(part))
        return { italic: true, text: part.slice(1, -1) };
      return { text: part };
    });

export const messageTime = seconds => {
  const date = new Date(Number(seconds) * 1000);
  if (Number.isNaN(date.getTime())) return '';
  const time = date.toLocaleTimeString('pt-BR', {
    hour: '2-digit',
    minute: '2-digit',
  });
  return date.toDateString() === new Date().toDateString()
    ? time
    : `${date.toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' })}, ${time}`;
};

// One AI window for the whole chat. It follows the conversation on screen.
const DOCK_KEY = 'rotta-ai-docked';
const remembered = () => {
  try {
    return window.localStorage.getItem(DOCK_KEY) === '1';
  } catch {
    return false;
  }
};
export const rottaAiWindow = reactive({
  open: false,
  minimized: false,
  docked: remembered(),
  view: 'chat',
  // Changes on every request to open, so the field gets the focus again.
  request: 0,
});

export const openRottaAi = (view = 'chat') =>
  Object.assign(rottaAiWindow, {
    open: true,
    minimized: false,
    view,
    request: rottaAiWindow.request + 1,
  });
export const closeRottaAi = () =>
  Object.assign(rottaAiWindow, { open: false, minimized: false });
export const toggleRottaAi = () =>
  rottaAiWindow.open && !rottaAiWindow.minimized
    ? closeRottaAi()
    : openRottaAi();
export const dockRottaAi = docked => {
  rottaAiWindow.docked = docked;
  rottaAiWindow.minimized = false;
  try {
    window.localStorage.setItem(DOCK_KEY, docked ? '1' : '0');
  } catch {
    // Private mode: it just is not remembered.
  }
};
