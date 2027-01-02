import { reactive } from 'vue';

// "Equipe": the window of who leads, the role of each person and the reports of
// the team, which only the master receives. The server decides who sees what.
export const ROLES = {
  master: {
    name: 'Master',
    icon: 'i-lucide-crown',
    about: 'Vê tudo e recebe os relatos da equipe.',
    can: [
      'Recebe na hora tudo o que a equipe relatar',
      'Responde e encerra os relatos',
      'Vê quem está online e quando cada um entrou',
      'Vê os créditos da IA em valores',
      'Pula as novidades e escolhe quem mais pode pular',
      'Convida, libera, pausa e demite atendentes',
    ],
  },
  manager: {
    name: 'Gerente',
    icon: 'i-lucide-shield-check',
    about: 'Toca a operação do dia a dia.',
    can: [
      'Atende todos os clientes',
      'Envia contrato, ordem de serviço e inventário',
      'Cuida dos pagamentos e do calendário',
      'Convida, libera, pausa e demite atendentes',
      'Acompanha os próprios relatos e as respostas',
    ],
  },
  agent: {
    name: 'Atendente',
    icon: 'i-lucide-headset',
    about: 'Conversa com os clientes. Faz só o que estiver ligado aqui.',
    can: [],
  },
};
export const roleOf = key =>
  ROLES[key] || {
    name: 'Sem cargo',
    icon: 'i-lucide-user-round',
    about: 'Continua com o acesso que já tinha.',
    can: [],
  };

export const teamWindow = reactive({
  open: false,
  minimized: false,
  tab: 'people',
  // '' until the server says it. Only master and manager have the window.
  role: '',
  // What who answers customers may do; null for everybody else, who may do it all.
  can: null,
  // The server already said who this person is, or could not be asked.
  known: false,
  // The master lets this person close "Novidades" without going through it.
  skipNews: false,
  // Reports nobody has looked at yet.
  waiting: 0,
  // The report that has just arrived, shown in the corner of the screen.
  notice: null,
  // Goes up when a report arrives, for the open list to read again.
  arrived: 0,
});

// How far somebody went in "Integração".
export const trainingText = ({
  started_at: started,
  finished_at: finished,
  done,
  chapters,
}) => {
  if (finished)
    return `Concluída em ${new Intl.DateTimeFormat('pt-BR', {
      day: '2-digit',
      month: '2-digit',
      timeZone: 'America/Sao_Paulo',
    }).format(new Date(finished))}`;
  if (!started) return 'Ainda não começou';
  return `Fez ${done} de ${chapters} capítulos`;
};
const CHAPTER_NAMES = {
  welcome: 'boas-vindas',
  journey: 'o caminho da mudança',
  screen: 'a tela',
  assistant: 'a Isabela',
  person: 'o aviso de pessoa',
  labels: 'as etiquetas',
  talk: 'conversar bem',
  documents: 'os documentos',
  calendar: 'datas',
  rules: 'o que fazemos ou não',
  safety: 'segurança',
};
// Where somebody got more wrong: what the lead can go over with them.
export const trainingHelp = ({ hard = [] }) =>
  hard.length
    ? `Errou mais em: ${hard.map(key => CHAPTER_NAMES[key]).join(', ')}`
    : '';

export const isMaster = () => teamWindow.role === 'master';
export const leads = () => ['master', 'manager'].includes(teamWindow.role);

export const isAgent = () => teamWindow.can !== null;
// The server is who denies: this only keeps the useless button off the screen.
export const may = permission => !isAgent() || !!teamWindow.can[permission];

export const openTeam = (tab = '') => {
  const first = isMaster() && teamWindow.waiting ? 'reports' : 'people';
  const wanted = tab === 'reports' && !isMaster() ? 'people' : tab;
  Object.assign(teamWindow, {
    open: true,
    minimized: false,
    tab: wanted || first,
    notice: null,
  });
};
export const closeTeam = () => {
  Object.assign(teamWindow, { open: false, minimized: false });
};

// Pushed by the server, only to the master.
export const reportArrived = report => {
  teamWindow.waiting += 1;
  teamWindow.arrived += 1;
  const reading =
    teamWindow.open && !teamWindow.minimized && teamWindow.tab === 'reports';
  if (!reading) teamWindow.notice = report;
};

// ---------- invites ----------
export const INVITES = {
  sending: { icon: 'i-lucide-loader-circle', text: 'Enviando o convite…' },
  sent: { icon: 'i-lucide-send', text: 'Convite enviado, ainda não abriu' },
  opened: { icon: 'i-lucide-mail-open', text: 'Abriu o convite' },
  failed: { icon: 'i-lucide-circle-alert', text: 'O WhatsApp não enviou' },
  unsure: {
    icon: 'i-lucide-circle-help',
    text: 'Não sei se chegou. Confira no WhatsApp antes de reenviar',
  },
  code: { icon: 'i-lucide-shield-question', text: 'Confirmando o número' },
  asked: { icon: 'i-lucide-hand', text: 'Esperando a sua aprovação' },
  expired: { icon: 'i-lucide-clock-alert', text: 'O convite venceu' },
};
const digits = value =>
  String(value || '')
    .replace(/\D/g, '')
    .replace(/^55(?=\d{10,11}$)/, '')
    .slice(0, 11);
export const formatPhone = value => {
  const number = digits(value);
  if (number.length < 3) return number;
  const rest = number.slice(2);
  const cut = rest.length > 8 ? 5 : 4;
  return rest.length > cut
    ? `(${number.slice(0, 2)}) ${rest.slice(0, cut)}-${rest.slice(cut)}`
    : `(${number.slice(0, 2)}) ${rest}`;
};
export const phoneReady = value => /^[1-9][1-9]9\d{8}$/.test(digits(value));

// ---------- who answers customers ----------
export const DAYS = [
  { short: 'D', name: 'Domingo' },
  { short: 'S', name: 'Segunda' },
  { short: 'T', name: 'Terça' },
  { short: 'Q', name: 'Quarta' },
  { short: 'Q', name: 'Quinta' },
  { short: 'S', name: 'Sexta' },
  { short: 'S', name: 'Sábado' },
];
export const hoursText = hours => {
  if (!hours?.days?.length) return 'Sem limite de horário';
  const key = [...hours.days].sort().join('');
  const known = { 12345: 'Segunda a sexta', 123456: 'Segunda a sábado' };
  const days =
    known[key] ||
    (key === '0123456'
      ? 'Todos os dias'
      : hours.days.map(day => DAYS[day].name.slice(0, 3)).join(', '));
  return `${days}, das ${hours.from} às ${hours.to}`;
};
export const permissionGroups = list =>
  [...new Set(list.map(({ group }) => group))].map(name => ({
    name,
    items: list.filter(({ group }) => group === name),
  }));

const OPEN = ['looking', 'approval'];
export const GROUPS = [
  { key: 'new', name: 'Novos', has: status => status === 'new' },
  { key: 'open', name: 'Em análise', has: status => OPEN.includes(status) },
  {
    key: 'done',
    name: 'Resolvidos',
    has: status => status !== 'new' && !OPEN.includes(status),
  },
  { key: 'all', name: 'Todos', has: () => true },
];
