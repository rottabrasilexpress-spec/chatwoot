import { closeReport, openReport } from 'dashboard/helper/rottaReport';
import { visible } from './newsTargets';

// The steps of each update (see newsConfig.js). `target` finds what the arrow
// points at; without it the card stays in the middle. `route` is the page of the
// step, and `before` leaves the page ready for it. No technical words: whoever
// reads this only uses the chat.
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
    '.cal-chip:not(.is-over)',
    '.cal-chip',
    '.cal-row__main',
  ].find(selector => document.querySelector(selector));
  if (chip) click(chip);
};

const CALENDAR_TOUR = [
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
      '.cal-chip.is-over',
      '.cal-row.is-over',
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
];

const FIXES_DEC_24 = [
  {
    route: CALENDAR,
    before: toMonth,
    target: first('.cal-chip.is-collected', '.cal-chip.is-over', '.cal-month'),
    title: 'Calendário mais certo',
    body: 'Alguns fretes apareciam com X e ainda estavam na estrada. Isso foi corrigido:',
    list: [
      [
        'i-lucide-x',
        'X agora é só para frete entregue. Pagamento não conta mais como prova',
      ],
      [
        'i-lucide-truck',
        'Já coletado e ainda na estrada: cartão com contorno e um sinal de certo',
      ],
      [
        'i-lucide-message-circle',
        'Clique no cliente para ver a frase da conversa que provou a coleta ou a entrega',
      ],
    ],
    after:
      'Quando ninguém disse se foi feita, o chat pergunta. É só responder.',
  },
  {
    icon: 'i-lucide-wrench',
    title: 'Outros ajustes',
    list: [
      [
        'i-lucide-wallet',
        'Financeiro: um comprovante podia contar em duas parcelas. Agora conta uma vez só',
      ],
      [
        'i-lucide-bell',
        'Aviso do dia: não mostra mais coleta ou entrega que já foi feita',
      ],
      [
        'i-lucide-map-pin',
        'Orçamento no hub: rua com nome de estado, como Rua Pará, não muda mais o preço',
      ],
    ],
  },
];

const REPORTS_TOUR = [
  {
    before: closeReport,
    target: onScreen('.rotta-report-trigger'),
    title: 'Novo botão: Relatar problema',
    body: 'Algo deu errado, travou ou você não sabe fazer? Avise por aqui, na hora. Fica sempre no fim do menu.',
    fallback:
      'No celular, abra o menu. O botão Relatar problema fica no fim dele.',
  },
  {
    before: () => openReport('new'),
    target: first('.rep-form__text', '.rep-form'),
    title: 'Conte do seu jeito',
    body: 'Escreva o quanto quiser. Ajuda muito dizer:',
    list: [
      ['i-lucide-mouse-pointer-click', 'onde você clicou'],
      ['i-lucide-eye', 'o que apareceu e o que você esperava'],
      ['i-lucide-user-round', 'o nome do cliente, se foi com um cliente'],
    ],
    after: 'Se você fechar a janela, o texto fica guardado.',
  },
  {
    before: () => openReport('new'),
    target: first('.rep-form__files', '.rep-form'),
    title: 'Mande foto ou vídeo',
    body: 'Anexe do celular ou do computador. No computador, dá para fotografar ou gravar a tela direto daqui.',
    after: 'Gravou? Clique no aviso Gravando, no canto da tela, para parar.',
  },
  {
    before: () => openReport('new'),
    target: first('.rep-tabs button:last-child', '.rep-tabs'),
    title: 'A resposta chega aqui',
    body: 'Em Enviados você acompanha cada relato. Quando alguém responder, o chat avisa.',
  },
  {
    before: closeReport,
    icon: 'i-lucide-heart-handshake',
    title: 'Pode relatar sem medo',
    body: 'Dúvida e ideia também valem. Às vezes a resposta é uma dica, às vezes é um ajuste no chat.',
  },
];

const DUE_DATES = [
  {
    icon: 'i-lucide-wallet',
    title: 'Financeiro com a data certa',
    body: 'Quando a coleta ou a entrega muda de dia, o Financeiro agora acompanha:',
    list: [
      [
        'i-lucide-calendar-check',
        'O vencimento das parcelas segue a data do Calendário, e não mais a do contrato',
      ],
      ['i-lucide-message-circle', 'A mensagem de cobrança usa essa mesma data'],
      [
        'i-lucide-truck',
        'Se a mudança já foi entregue, a cobrança não fala da entrega como se ainda fosse acontecer',
      ],
    ],
    after:
      'Se o chat avisar que uma data não bate, corrija o texto antes de enviar.',
  },
];

const AFTER_QUOTE = [
  {
    icon: 'i-lucide-message-circle',
    title: 'Mensagem nova depois do orçamento',
    body: 'Uns 10 segundos depois de cada orçamento novo, o cliente recebe mais uma mensagem. Ela chama para escolher a opção, combinar o dia e fazer o contrato.',
    list: [
      ['i-lucide-check', 'Sai sozinha. Você não precisa escrever nada'],
      [
        'i-lucide-calendar-check',
        'Ela não garante a data: a reserva só vale com o contrato feito',
      ],
      [
        'i-lucide-equal',
        'Orçamento refeito e pedido de desconto continuam como antes',
      ],
    ],
    after:
      'Quando o cliente responde, a Isabela continua a conversa. Se a IA estiver desligada para ele, quem responde é você.',
  },
  {
    icon: 'i-lucide-messages-square',
    title: 'Isabela com menos frase pronta',
    body: 'As respostas dela e os follow-ups (as mensagens para quem parou de responder) agora partem do que cada cliente contou.',
    list: [
      [
        'i-lucide-map-pin',
        'O follow-up lembra de algo da conversa, como a cidade ou um móvel',
      ],
      ['i-lucide-shield-check', 'Ele não promete desconto nem prazo'],
    ],
    after: 'Viu uma frase estranha? Conte em Relatar problema, no fim do menu.',
  },
];

const BETTER_ALERT = [
  {
    icon: 'i-lucide-shield-check',
    title: 'O alerta de contradição erra menos',
    body: 'É o aviso que aparece quando a sua mensagem não bate com a conversa. Às vezes ele reclamava de algo que estava certo. Agora:',
    list: [
      [
        'i-lucide-message-circle',
        'Vale o valor e a data que o cliente disse por último',
      ],
      [
        'i-lucide-calendar-days',
        'Você pode perguntar se a data é flexível sem receber alerta',
      ],
      [
        'i-lucide-package',
        'Dizer que a empresa não embala está certo e passa direto',
      ],
      ['i-lucide-lock', 'Nota interna não conta, porque o cliente não vê'],
    ],
    after:
      'A Isabela passa pela mesma conferência antes de responder. Se o alerta aparecer e você tiver razão, clique em Enviar mesmo assim.',
  },
];

const FINISHING = [
  {
    icon: 'i-lucide-badge-check',
    title: 'O chat avisa quando a mudança acabou',
    body: 'A IA acompanha a conversa e os pagamentos. Quando a mudança foi entregue e está toda paga, aparece no canto a pergunta "Esta mudança já acabou?".',
    list: [
      [
        'i-lucide-check',
        'Finalizar: a etiqueta muda de Clientes fechados para Finalizados sozinha. Dá para desfazer',
      ],
      ['i-lucide-clock-3', 'Ainda não: o chat pergunta de novo no outro dia'],
      [
        'i-lucide-tag',
        'As outras etiquetas não mudam. Caio Atenção continua até alguém tirar',
      ],
    ],
    after:
      'Confira a lista antes de clicar. Ela mostra a entrega, o pagamento, o contrato e o inventário. Você também acha isso na ficha do cliente, no Calendário.',
  },
  {
    icon: 'i-lucide-signature',
    title: 'Aviso de assinatura que falta',
    body: 'O link da ClickSign tem prazo. Se o cliente não assinou o contrato ou o inventário, o chat avisa antes de vencer, com a mensagem pronta.',
    list: [
      [
        'i-lucide-message-square-text',
        'Pôr na conversa: a mensagem vai para o campo de texto. Leia e envie',
      ],
      [
        'i-lucide-bell-ring',
        'Lembrete da ClickSign: manda o link de novo no WhatsApp do cliente',
      ],
      [
        'i-lucide-file-pen-line',
        'Se o prazo já venceu, abra o documento e envie outra vez',
      ],
    ],
    after:
      'Quando alguém avisa o cliente, o aviso some para todos por algumas horas.',
  },
  {
    icon: 'i-lucide-wrench',
    title: 'Dois consertos',
    list: [
      [
        'i-lucide-users',
        'O mesmo cliente podia aparecer duas vezes na lista. Agora cada cliente tem uma conversa só',
      ],
      [
        'i-lucide-calendar-check',
        'A janela do contrato e do inventário mostra a data do Calendário e diz quando a mudança já foi entregue',
      ],
    ],
  },
];

const FINISHED_REST = [
  {
    icon: 'i-lucide-signature',
    title: 'Cliente finalizado sai do aviso de assinatura',
    body: 'O aviso "Falta o cliente assinar" agora mostra só quem está em Clientes fechados. Quando a mudança vai para Finalizados, o chat não pede mais a assinatura.',
    after:
      'Se ainda precisar da assinatura do cliente, peça antes de clicar em Finalizar.',
  },
];

const RELEASE_STEPS = {
  '2026-12-23-calendario': CALENDAR_TOUR,
  '2026-12-24-ajustes': FIXES_DEC_24,
  '2026-12-24-relatos': REPORTS_TOUR,
  '2026-12-24-vencimento': DUE_DATES,
  '2026-12-24-voz-da-isabela': AFTER_QUOTE,
  '2026-12-24b-alerta': BETTER_ALERT,
  '2026-12-24c-finalizar': FINISHING,
  '2026-12-24d-finalizados': FINISHED_REST,
};
const THE_END = {
  icon: 'i-lucide-circle-check',
  title: 'Pronto!',
  body: 'Você já conhece as novidades. A cada atualização o chat mostra o que mudou.',
};
// A short notice does not need a last page only to say it is over.
const LONG = 7;

export const stepsOf = releases => {
  const steps = releases.flatMap(id => RELEASE_STEPS[id] || []);
  return steps.length > LONG ? [...steps, THE_END] : steps;
};
