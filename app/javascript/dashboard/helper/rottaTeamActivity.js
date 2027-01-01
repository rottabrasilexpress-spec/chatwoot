// Words and days of "Atividade" and "Auditora", in the window Equipe.
const ZONE = 'America/Sao_Paulo';
export const clock = value =>
  new Intl.DateTimeFormat('pt-BR', {
    hour: '2-digit',
    minute: '2-digit',
    timeZone: ZONE,
  }).format(new Date(value));
export const dayOf = (date = new Date()) =>
  new Intl.DateTimeFormat('en-CA', { timeZone: ZONE }).format(date);
// Noon keeps the day the same in any time zone of the computer.
export const moveDay = (day, by) => {
  const date = new Date(`${day}T12:00:00-03:00`);
  date.setUTCDate(date.getUTCDate() + by);
  return dayOf(date);
};
export const dayText = (day, today = dayOf()) => {
  if (day === today) return 'Hoje';
  if (day === moveDay(today, -1)) return 'Ontem';
  return new Intl.DateTimeFormat('pt-BR', {
    weekday: 'short',
    day: '2-digit',
    month: '2-digit',
    timeZone: ZONE,
  }).format(new Date(`${day}T12:00:00-03:00`));
};
export const spent = seconds => {
  const minutes = Math.round((seconds || 0) / 60);
  if (minutes < 60) return `${minutes} min`;
  const rest = minutes % 60;
  return `${Math.floor(minutes / 60)} h${rest ? ` ${rest} min` : ''}`;
};

export const ACTS = {
  message: 'i-lucide-message-circle',
  note: 'i-lucide-sticky-note',
  label: 'i-lucide-tag',
  customer: 'i-lucide-user-round',
  document: 'i-lucide-file-pen-line',
  freight: 'i-lucide-truck',
  money: 'i-lucide-banknote',
  team: 'i-lucide-users-round',
  settings: 'i-lucide-settings-2',
  warning: 'i-lucide-triangle-alert',
};
export const actText = act =>
  act.kind === 'message' && act.times > 1
    ? `Enviou ${act.times} mensagens`
    : act.text;

export const FINDINGS = {
  harsh: { name: 'Resposta ríspida', icon: 'i-lucide-frown' },
  wrong_info: { name: 'Informação errada', icon: 'i-lucide-circle-x' },
  rushed: { name: 'Antecipou algo', icon: 'i-lucide-fast-forward' },
  promised: { name: 'Prometeu sem confirmar', icon: 'i-lucide-hand-heart' },
  ignored: { name: 'Não respondeu a pergunta', icon: 'i-lucide-ear-off' },
  unclear: { name: 'Mensagem confusa', icon: 'i-lucide-circle-help' },
  praise: { name: 'Mandou bem', icon: 'i-lucide-thumbs-up' },
};
export const WEIGHTS = { high: 'Grave', medium: 'Atenção', low: 'Leve' };
