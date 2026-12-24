import { reactive } from 'vue';
import { useAlert } from 'dashboard/composables';
import { recentErrors } from './errorTrail';

// "Relatar problema": the window, what is being written and what goes along.
export const KINDS = [
  {
    key: 'problem',
    name: 'Algo deu errado',
    icon: 'i-lucide-bug',
    question: 'O que aconteceu?',
    hint: 'Conte com calma: onde você clicou, o que esperava e o que apareceu. Se foi com um cliente, diga o nome.',
  },
  {
    key: 'doubt',
    name: 'Não sei fazer',
    icon: 'i-lucide-circle-help',
    question: 'O que você quer fazer?',
    hint: 'Diga o que está tentando fazer e onde parou.',
  },
  {
    key: 'idea',
    name: 'Tenho uma ideia',
    icon: 'i-lucide-lightbulb',
    question: 'Qual é a ideia?',
    hint: 'O que deixaria o seu trabalho mais fácil?',
  },
];
export const kindOf = key => KINDS.find(kind => kind.key === key) || KINDS[0];

const STATUS = {
  new: { name: 'Recebido', tone: 'quiet', icon: 'i-lucide-inbox' },
  looking: { name: 'Em análise', tone: 'amber', icon: 'i-lucide-search' },
  approval: { name: 'Em análise', tone: 'amber', icon: 'i-lucide-search' },
  fixed: { name: 'Corrigido', tone: 'green', icon: 'i-lucide-check' },
  guided: {
    name: 'Respondido',
    tone: 'green',
    icon: 'i-lucide-message-circle',
  },
  later: {
    name: 'Anotado para depois',
    tone: 'quiet',
    icon: 'i-lucide-calendar-clock',
  },
  closed: { name: 'Encerrado', tone: 'quiet', icon: 'i-lucide-check' },
};
export const statusOf = key => STATUS[key] || STATUS.new;

export const MAX_FILES = 10;
export const MAX_MB = 50;
const DRAFT_KEY = 'rotta_report_draft';

const savedDraft = () => {
  try {
    const { kind, message } = JSON.parse(localStorage.getItem(DRAFT_KEY)) || {};
    return { kind: kindOf(kind).key, message: String(message || '') };
  } catch {
    return { kind: KINDS[0].key, message: '' };
  }
};

export const reportWindow = reactive({
  open: false,
  minimized: false,
  tab: 'new',
  // The page where the person was when something went wrong.
  page: '',
  unseen: 0,
});
// Closing the window, or the browser, does not lose what was written.
export const draft = reactive({ ...savedDraft(), files: [] });
export const keepDraft = () => {
  try {
    const { kind, message } = draft;
    localStorage.setItem(DRAFT_KEY, JSON.stringify({ kind, message }));
  } catch {
    // It stays while the page is open.
  }
};
export const clearDraft = () => {
  draft.files.forEach(({ preview }) => preview && URL.revokeObjectURL(preview));
  Object.assign(draft, { kind: KINDS[0].key, message: '', files: [] });
  keepDraft();
};

export const openReport = (tab = 'new') => {
  if (!reportWindow.open) reportWindow.page = window.location.pathname;
  Object.assign(reportWindow, { open: true, minimized: false, tab });
};
export const closeReport = () => {
  Object.assign(reportWindow, { open: false, minimized: false });
};

// Pushed by the server when somebody answers a report of this person.
export const reportAnswered = ({ number } = {}) => {
  reportWindow.unseen += 1;
  useAlert(`Seu relato nº ${number} foi respondido. Veja em Relatar problema.`);
};

// '' when the file can go.
export const fileProblem = (file, count) => {
  if (count >= MAX_FILES) return `São até ${MAX_FILES} arquivos por relato.`;
  if (!/^(image|video)\/|^application\/pdf$/.test(file.type))
    return `${file.name || 'Esse arquivo'} não é foto, vídeo nem PDF.`;
  if (file.size > MAX_MB * 1024 * 1024)
    return `${file.name || 'O arquivo'} passa de ${MAX_MB} MB. Envie um vídeo mais curto.`;
  return '';
};
export const fileSize = bytes =>
  bytes < 1024 * 1024
    ? `${Math.max(1, Math.round(bytes / 1024))} KB`
    : `${(bytes / 1024 / 1024).toFixed(1).replace('.', ',')} MB`;

const version = () =>
  [...document.querySelectorAll('script[src]')]
    .map(({ src }) => src.match(/dashboard-[\w-]+(?=\.js)/)?.[0])
    .find(Boolean) || '';

// What helps to find the cause, so nobody has to explain it.
export const reportContext = () => {
  const now = window.location.pathname;
  const { page } = reportWindow;
  const conversation = `${page} ${now}`.match(/conversations\/(\d+)/)?.[1];
  return {
    page: page && page !== now ? `${page} > ${now}` : now,
    conversation_id: conversation || '',
    browser: navigator.userAgent,
    screen: `${window.innerWidth}x${window.innerHeight} (${window.devicePixelRatio})`,
    version: version(),
    theme: document.body.classList.contains('dark') ? 'escuro' : 'claro',
    online: String(navigator.onLine),
    errors: recentErrors(),
  };
};
