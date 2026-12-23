import { visible } from './newsTargets';

// The steps of the current update (see newsConfig.js). `target` finds what the
// arrow points at; without it the card stays in the middle. `route` is the page
// of the step, and `before` leaves the page ready for it.
const CALENDAR = { name: 'rotta_calendar' };
const onScreen = selector => () => visible(document.querySelector(selector));
const first =
  (...selectors) =>
  () =>
    selectors
      .flatMap(selector => [...document.querySelectorAll(selector)])
      .map(visible)
      .find(Boolean) || null;
const click = selector => document.querySelector(selector)?.click();
const toMonth = () => {
  click('.cal-side__close');
  click('.cal-top__views button:not(.is-on):first-child');
};
// A client with somebody to hire shows more; any other one will do.
const openClient = () => {
  if (document.querySelector('.cal-move')) return;
  const chip = [
    '.cal-chip:has(.cal-chip__crew:not(.is-doubt))',
    '.cal-chip:not(.is-done)',
    '.cal-chip',
    '.cal-row__main',
  ].find(selector => document.querySelector(selector));
  if (chip) click(chip);
};

export const STEPS = [
  {
    icon: 'i-lucide-sparkles',
    title: 'Novidades do chat',
    body: 'Em uns 2 minutos mostramos o que mudou. Leia cada passo e clique em Próximo. É só uma vez.',
  },
  {
    target: onScreen('a[href$="/calendario"]'),
    title: 'O Calendário fica aqui',
    body: 'Ele mostra as coletas e as entregas de todos os clientes fechados. O número ao lado é quanta equipe ainda falta contratar para os próximos 5 dias.',
    fallback: 'No celular, abra o menu e toque em Calendário.',
  },
  {
    route: CALENDAR,
    before: toMonth,
    target: onScreen('.cal-filters'),
    title: 'Verde é coleta, vermelho é entrega',
    body: 'Amarelo é o que espera por você. Clique em um destes botões para ver só aquilo e clique de novo para voltar.',
  },
  {
    route: CALENDAR,
    target: first(
      '.cal-chip.is-done',
      '.cal-row.is-done',
      '.cal-filters .is-done'
    ),
    title: 'X é frete que já acabou',
    body: 'O cartão fica cinza e com um X quando:',
    list: [
      ['i-lucide-tag', 'o cliente entra em Finalizados'],
      [
        'i-lucide-message-circle',
        'a conversa diz que foi entregue, ou o cliente agradece depois da entrega',
      ],
      ['i-lucide-wallet', 'a parcela da entrega foi paga e o dia passou'],
      ['i-lucide-check', 'alguém clica em Já foi entregue'],
    ],
  },
  {
    route: CALENDAR,
    target: first('.cal-day.is-off', '.cal-day.is-holiday', '.cal-month__off'),
    title: 'Feriados marcados em roxo',
    body: 'Aparecem os feriados nacionais e os pontos facultativos. Se houver coleta ou entrega nesse dia, confirme com o motorista, a equipe e o prédio.',
    after: 'Feriado só da cidade ou do estado não aparece aqui.',
    fallback: 'Neste mês não há feriado.',
  },
  {
    route: CALENDAR,
    target: onScreen('.cal-top__views'),
    title: 'Três jeitos de ver',
    list: [
      ['i-lucide-calendar-days', 'Mês: um cartão por coleta e por entrega'],
      [
        'i-lucide-route',
        'Viagens: cada frete numa linha, da coleta até a entrega',
      ],
      ['i-lucide-list', 'Lista: dia a dia, com os botões à mão'],
    ],
  },
  {
    route: CALENDAR,
    before: openClient,
    target: first('.cal-hire', '.cal-move'),
    title: 'O que falta contratar',
    body: 'Clique em um cliente para abrir a ficha. Os ajudantes e o montador aparecem no topo, separados por coleta e entrega, com os móveis pelo nome.',
    after:
      'Contratou? Clique em Já contratei. Vale para toda a equipe e dá para desfazer.',
  },
  {
    route: CALENDAR,
    before: openClient,
    target: first('.cal-trip', '.cal-move'),
    title: 'Datas e confirmação',
    body: 'Aqui ficam os dias, os endereços e o botão Já foi coletado ou Já foi entregue.',
    list: [
      ['i-lucide-calendar-cog', 'Mudar datas: escolha o dia novo'],
      [
        'i-lucide-sparkles',
        'Ler a conversa: a IA procura se combinaram outro dia',
      ],
    ],
    after:
      'Quando você combina outra data com o cliente na conversa, a IA muda sozinha e mostra um aviso com o botão Desfazer.',
  },
  {
    route: CALENDAR,
    before: openClient,
    target: first('.cal-move__actions', '.cal-move'),
    title: 'Atalhos do cliente',
    body: 'Conversa, mapa da rota, documentos e financeiro do cliente abrem daqui, sem procurar na lista.',
  },
  {
    icon: 'i-lucide-bell',
    title: 'O chat vai perguntar pela equipe',
    body: 'Faltando 5 dias ou menos, aparece um aviso no canto da tela com quem falta contratar.',
    list: [
      ['i-lucide-check', 'Já contratei: some para todos'],
      ['i-lucide-clock-3', 'Ainda não: pergunta de novo mais tarde'],
    ],
  },
  {
    icon: 'i-lucide-layers',
    title: 'Também chegou nestes dias',
    list: [
      [
        'i-lucide-bot',
        'Pergunte para IA: botão junto do campo de mensagem. Pergunte por texto ou voz sobre o cliente aberto',
      ],
      [
        'i-lucide-wallet',
        'Financeiro: parcelas pagas e a receber no perfil do cliente',
      ],
      [
        'i-lucide-battery-medium',
        'Créditos: quanto resta da IA, no fim do menu',
      ],
      ['i-lucide-palette', 'Cores: escolha as cores do chat, no fim do menu'],
    ],
  },
  {
    icon: 'i-lucide-circle-check',
    title: 'Pronto!',
    body: 'Você já conhece as novidades. A cada atualização aparece um passo a passo novo como este.',
  },
];
