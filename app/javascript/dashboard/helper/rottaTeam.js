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
      'Acompanha os próprios relatos e as respostas',
    ],
  },
  agent: {
    name: 'Atendente',
    icon: 'i-lucide-headset',
    about: 'Conversa com os clientes.',
    can: [
      'Atende os clientes nas conversas que pode ver',
      'Acompanha os próprios relatos e as respostas',
    ],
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
  // Reports nobody has looked at yet.
  waiting: 0,
  // The report that has just arrived, shown in the corner of the screen.
  notice: null,
  // Goes up when a report arrives, for the open list to read again.
  arrived: 0,
});

export const isMaster = () => teamWindow.role === 'master';
export const leads = () => ['master', 'manager'].includes(teamWindow.role);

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
