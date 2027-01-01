import { closeReport, openReport } from 'dashboard/helper/rottaReport';
import { visible } from './newsTargets';

// The steps of each update (see newsConfig.js). `target` finds what the arrow
// points at; without it the card stays in the middle. `route` is the page of the
// step, and `before` leaves the page ready for it. No technical words: whoever
// reads this only uses the chat.
// `demo` opens the real component on the screen, with an invented client, and
// `focus` is what gets circled there. `act` presses a button of the example (or
// writes in it); `before` leaves the page, or the example, ready for the step.
const CALENDAR = { name: 'rotta_calendar' };
const onScreen = selector => () => visible(document.querySelector(selector));
const first =
  (...selectors) =>
  () =>
    selectors
      .flatMap(selector => [...document.querySelectorAll(selector)])
      .map(visible)
      .find(Boolean) || null;
// Something in the menu, brought into view when the menu is scrolled.
const inMenu = selector => () => {
  const element = document.querySelector(selector);
  if (element && !visible(element)) element.scrollIntoView({ block: 'center' });
  return visible(element);
};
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

// The two notices on the corner, one button at a time. `demo` draws the real
// notice with an invented client inside the card (NewsDemo.vue).
const CORNER_GUIDE = [
  {
    icon: 'i-lucide-bell',
    title: 'Dois avisos no canto da tela',
    body: 'O chat acompanha as conversas, os pagamentos e as assinaturas. Quando algo depende de você, aparece um aviso no canto. Veja como usar cada um.',
    list: [
      [
        'i-lucide-badge-check',
        'Verde: a mudança acabou e já pode ir para Finalizados',
      ],
      [
        'i-lucide-signature',
        'Laranja: falta o cliente assinar o contrato ou o inventário',
      ],
    ],
  },
  {
    icon: 'i-lucide-badge-check',
    demo: { scene: 'finish', focus: '.cal-checks' },
    title: 'A mudança já acabou?',
    body: 'Este aviso aparece quando a mudança foi entregue e está toda paga. A lista mostra o que o chat encontrou. Confira antes de clicar.',
  },
  {
    icon: 'i-lucide-badge-check',
    demo: { scene: 'finish', focus: '.fin-btn.is-good' },
    title: 'Finalizar troca a etiqueta',
    body: 'O cliente sai de Clientes fechados e vai para Finalizados. As outras etiquetas não mudam.',
    list: [
      ['i-lucide-undo-2', 'Clicou errado? Use Desfazer, que aparece na hora'],
      ['i-lucide-clock-3', 'Ainda não: o chat pergunta de novo amanhã'],
    ],
    after:
      'Cliente finalizado não aparece mais no aviso de assinatura. Se ainda precisar dela, peça antes.',
  },
  {
    icon: 'i-lucide-signature',
    demo: { scene: 'sign', focus: '.cal-notice__who' },
    title: 'Quem falta assinar',
    body: 'Aqui aparecem o cliente, o documento e até quando o link funciona. Vermelho quer dizer que vence hoje ou que já venceu.',
    after: 'Clique no nome para abrir ou fechar as opções.',
  },
  {
    icon: 'i-lucide-bell-ring',
    demo: { scene: 'sign', focus: '[data-act="charge"]' },
    title: 'Enviar lembrete agora',
    body: 'Um clique e já vai. O chat não pergunta de novo. Saem duas coisas juntas:',
    list: [
      ['i-lucide-link', 'O link da ClickSign, para quem ainda não assinou'],
      [
        'i-lucide-message-circle',
        'A mensagem que está na tela, no WhatsApp do cliente',
      ],
    ],
    after: 'Leia a mensagem antes de clicar. Ela muda conforme a situação.',
  },
  {
    icon: 'i-lucide-message-square-text',
    demo: { scene: 'sign', focus: '[data-act="write"]' },
    title: 'Cobrar por texto',
    body: 'Use quando quiser escrever do seu jeito. A conversa abre com a mensagem pronta no campo de texto, e você muda o que quiser.',
    after: 'Aqui nada sai sozinho. O cliente só recebe quando você enviar.',
  },
  {
    icon: 'i-lucide-alarm-clock',
    demo: { scene: 'sign', focus: '[data-act="later"]' },
    title: 'Lembrar mais tarde',
    body: 'Não é hora de cobrar? O aviso some só para você e volta sozinho. O botão já diz quando:',
    list: [
      ['i-lucide-clock-3', 'Vence hoje ou amanhã: volta em 4 horas'],
      ['i-lucide-calendar-days', 'Ainda tem prazo: volta amanhã'],
      ['i-lucide-calendar-x', 'Já venceu: volta em 3 dias'],
    ],
  },
  {
    icon: 'i-lucide-send',
    demo: { scene: 'expired', focus: '[data-act="charge"]' },
    title: 'O prazo venceu? Reenvie',
    body: 'Link vencido não abre mais. Este botão manda o mesmo documento com link e prazo novos, e a mensagem explica isso ao cliente.',
    list: [
      [
        'i-lucide-truck',
        'No inventário, o motorista também recebe e assina de novo',
      ],
      [
        'i-lucide-file-pen-line',
        'Mudou data, item ou endereço? Não reenvie. Clique em Abrir o inventário e refaça',
      ],
    ],
  },
  {
    icon: 'i-lucide-circle-check',
    demo: { scene: 'sent', focus: '.cal-sign__sent' },
    title: 'Como saber que foi',
    body: 'Os dois vistos verdes confirmam o link e a mensagem. Quando o cliente assinar, o aviso some para toda a equipe.',
    after:
      'Se a mensagem não sair, aparece o botão Enviar a mensagem. O link não vai de novo.',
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

// The card with every quote of the client, in the move profile.
const QUOTES_GUIDE = [
  {
    icon: 'i-lucide-history',
    demo: { scene: 'quotes', focus: '.qt__row .qt__prices' },
    title: 'Todos os orçamentos do cliente juntos',
    body: 'Abra o perfil da mudança. Logo abaixo do valor está o cartão Orçamentos enviados, com o último em cima.',
    list: [
      ['i-lucide-wallet', 'O valor com tudo e o valor só do transporte'],
      ['i-lucide-calendar-days', 'O dia em que cada um foi enviado'],
    ],
  },
  {
    icon: 'i-lucide-list-checks',
    demo: { scene: 'quotes', focus: '.qt__changes' },
    title: 'O que mudou de um para o outro',
    body: 'Veja o que entrou, o que saiu e se o valor subiu ou baixou. Não precisa mais procurar na conversa.',
    after: 'Clique em “itens” para ver a lista inteira daquele orçamento.',
  },
  {
    icon: 'i-lucide-mouse-pointer-click',
    demo: { scene: 'quotes', focus: '.qt__use' },
    title: 'O cliente fechou por outro valor?',
    body: 'Clique em Usar este valor. Ele vai para o campo Valor do perfil. Se já tiver um valor lá, o chat pergunta antes de trocar.',
    after:
      'Só vale depois de clicar em Salvar perfil. O cliente não recebe nada.',
  },
  {
    icon: 'i-lucide-message-circle',
    demo: { scene: 'quotes', focus: '.qt__link' },
    title: 'Ver na conversa',
    body: 'Este botão leva direto à mensagem em que o orçamento foi enviado. Bom para ler o que o cliente respondeu.',
  },
  {
    icon: 'i-lucide-wrench',
    title: 'Também melhoramos',
    list: [
      [
        'i-lucide-truck',
        'Motorista trocado: no hub, o motorista antigo podia voltar para o frete. Isso não acontece mais',
      ],
      [
        'i-lucide-messages-square',
        'Pedido de desconto e orçamento refeito: a mensagem ao cliente explica o motivo de um jeito mais natural',
      ],
    ],
    after:
      'Se o hub está aberto há dias no seu computador, atualize a página dele uma vez.',
  },
];

// The queue of the clients whose move is months away.
const FUTURE_GUIDE = [
  {
    icon: 'i-lucide-calendar-clock',
    demo: { scene: 'future', focus: '.fmc__when' },
    title: 'Etiqueta nova: Mudança futura',
    body: 'É para quem só vai mudar daqui a alguns meses. O alto do perfil mostra a data, quanto falta e quem disse. Esse cliente não é mais arquivado antes da hora.',
    after:
      'Quem pede para deixar para mais pra frente entra sozinho nessa etiqueta.',
  },
  {
    icon: 'i-lucide-send',
    demo: { scene: 'future', focus: '.fmc__step' },
    title: 'O chat chama na hora certa',
    body: 'Você não precisa lembrar. As mensagens saem sozinhas:',
    list: [
      ['i-lucide-clock-3', 'Uma uns 45 dias antes da mudança'],
      ['i-lucide-clock-3', 'Outra uns 20 dias antes, se ele não responder'],
      [
        'i-lucide-circle-help',
        'Sem data nenhuma: pergunta o mês depois de 30 dias',
      ],
    ],
    after:
      'Com Caio Atenção ou Kelvin no cliente, a mensagem espera vocês terminarem.',
  },
  {
    icon: 'i-lucide-mouse-pointer-click',
    demo: { scene: 'future', focus: '.fma' },
    title: 'Mudar, enviar ou tirar',
    body: 'Os botões ficam no cartão do perfil. Enviar e tirar pedem um segundo clique, para ninguém fazer sem querer.',
    list: [
      ['i-lucide-calendar-days', 'Mudar a data: escolha o dia ou só o mês'],
      ['i-lucide-send', 'Enviar agora: a mensagem sai em até 2 minutos'],
      ['i-lucide-x', 'Tirar da fila: o cliente fica sem essa etiqueta'],
    ],
  },
  {
    demo: { scene: 'future', focus: '.fmc' },
    icon: 'i-lucide-tag',
    title: 'Colocou a etiqueta à mão?',
    body: 'O chat pergunta na hora quando vai ser a mudança. Vale o dia certo, só o mês ou “Sem data”.',
    after:
      'A lista de todos que estão esperando a data fica no alto da página Follow-up.',
  },
  {
    icon: 'i-lucide-wrench',
    title: 'Follow-up com dois consertos',
    list: [
      [
        'i-lucide-calendar-x',
        'Se a data que o cliente deu já passou, a mensagem pergunta o novo dia. E nunca diz que a mudança está marcada sem contrato',
      ],
      [
        'i-lucide-bot',
        'A Isabela agora lembra do que o follow-up perguntou. Se o cliente responder só “sim”, ela sabe do que se trata',
      ],
    ],
  },
];

const CONTRACT_AND_PDF = [
  {
    icon: 'i-lucide-file-check-2',
    demo: { scene: 'contract', focus: '.qt__chosen' },
    title: 'O valor contratado em destaque',
    body: 'No cartão Orçamentos enviados, o valor que vale para o cliente fica grande, em verde, no alto. Tanto faz se é do primeiro orçamento ou do último.',
    list: [
      ['i-lucide-file-check-2', 'Contrato assinado: vale o valor do contrato'],
      [
        'i-lucide-circle-check',
        'Ainda sem contrato: vale o valor que está no perfil',
      ],
    ],
    after:
      'Ao lado do valor está escrito se é com os serviços ou só o transporte.',
  },
  {
    icon: 'i-lucide-file-text',
    demo: { scene: 'contract', focus: '.is-pdf' },
    title: 'PDF de cada orçamento',
    body: 'O cliente pediu o orçamento em PDF? Clique em PDF naquele orçamento. O arquivo sai com o valor e a lista dele, e não de outro.',
    list: [
      ['i-lucide-arrow-down-to-line', 'Baixar: guarda no seu aparelho'],
      [
        'i-lucide-paperclip',
        'Pôr na conversa: deixa o arquivo no campo de mensagem',
      ],
    ],
    after: 'Nada sai sozinho. Você confere e clica em enviar.',
  },
  {
    target: onScreen('.rotta-news-trigger'),
    title: 'Novidades fica aqui',
    body: 'Tudo o que mudou no chat, separado por dia. Abra quando quiser lembrar como algo funciona e veja de novo na tela.',
    fallback: 'No celular, abra o menu. Novidades fica no fim dele.',
  },
  {
    icon: 'i-lucide-wrench',
    title: 'Dois consertos',
    list: [
      [
        'i-lucide-mic',
        'Áudio, foto, vídeo e PDF não aparecem mais com um nome estranho em cima, como “audiomessage”',
      ],
      [
        'i-lucide-tag',
        'Caio Atenção: quando o cliente manda documento, a etiqueta fica até alguém ver. Antes ela podia sair junto com a resposta do desconto',
      ],
    ],
  },
];

const ATTENTION_AND_PDF = [
  {
    icon: 'i-lucide-wrench',
    title: 'Mais dois ajustes',
    list: [
      [
        'i-lucide-tag',
        'Caio Atenção também fica quando o cliente pede para falar com uma pessoa ou faz uma reclamação, mesmo depois da resposta do desconto',
      ],
      [
        'i-lucide-file-text',
        'O PDF do orçamento que o cliente contratou não mostra mais o aviso de vencido',
      ],
    ],
  },
];

const SAME_DAY_PDF = [
  {
    icon: 'i-lucide-wrench',
    title: 'Dois consertos rápidos',
    list: [
      [
        'i-lucide-file-text',
        'Dois orçamentos enviados no mesmo dia: agora os dois PDFs entram no campo de mensagem, cada um com o seu valor',
      ],
      [
        'i-lucide-refresh-cw',
        'Se você atualizar a página bem na hora de uma atualização do chat, ela espera o sistema voltar em vez de pedir para entrar de novo',
      ],
    ],
  },
];

const DRIVER_GROUP = [
  {
    icon: 'i-ph-whatsapp-logo',
    title: 'O grupo do motorista volta a ser criado sozinho',
    body: 'Em alguns computadores aparecia “Extensão não instalada” mesmo com ela instalada. Se aparecer para você, troque pela nova uma vez só:',
    list: [
      [
        'i-lucide-trash-2',
        'Na página de extensões do navegador, remova a Rotta Controller WhatsApp antiga',
      ],
      [
        'i-lucide-download',
        'No Inventário, clique em Baixar extensão e siga o Como instalar',
      ],
    ],
    after: 'Se já aparece “Extensão ativa”, não precisa fazer nada.',
  },
  {
    icon: 'i-lucide-undo-2',
    title: 'Desfazer agora desfaz tudo',
    body: 'Se alguém clicar em Finalizar por engano e desfizer, a entrega que aquele clique marcou também volta. Antes ela continuava riscada no Calendário.',
  },
];

const FEWER_MISSES = [
  {
    target: inMenu('a[href$="/label/caio-atencao"]'),
    fallback: 'No celular, abra o menu e toque em Caio Atenção.',
    icon: 'i-lucide-bell-ring',
    title: 'Cliente fechado não fica sem resposta',
    body: 'A etiqueta Caio Atenção agora entra sozinha nestes casos:',
    list: [
      [
        'i-lucide-clock',
        'Ele fez uma pergunta e ninguém respondeu em 30 minutos',
      ],
      [
        'i-lucide-message-circle-warning',
        'Ele avisou algo importante, como “faltou uma caixa”, e ninguém respondeu em 30 minutos',
      ],
      [
        'i-lucide-calendar-days',
        'Ele pediu outro dia, mesmo sem escrever “remarcar”',
      ],
      [
        'i-lucide-map-pin',
        'Ele mudou o endereço ou quer levar mais alguma coisa',
      ],
    ],
  },
  {
    icon: 'i-lucide-message-circle-question',
    title: 'O chat entende melhor o que o cliente quis dizer',
    list: [
      [
        'i-lucide-check',
        '“Não vou precisar de ajudante, quero fechar”: agora conta como quem quer fechar',
      ],
      [
        'i-lucide-archive-restore',
        'Quem estava em Arquivados e pede para mudar a data ou o orçamento volta para o atendimento',
      ],
      [
        'i-lucide-archive',
        '“Já fechei com outra, futuramente chamo vocês” vai para Arquivados. Quem recusa depois que mantivemos o valor também; quem só achou caro antes da nossa resposta, não',
      ],
      [
        'i-lucide-package-x',
        '“A geladeira está quebrada, essa não vai” não é mais tratado como reclamação',
      ],
    ],
  },
];

const ARCHIVED_CLIENTS = [
  {
    target: inMenu('a[href$="/archived/conversations"]'),
    fallback: 'No celular, abra o menu e toque em Arquivados.',
    icon: 'i-lucide-archive-restore',
    title: 'A Isabela responde quem está em Arquivados',
    body: 'Antes, um “bom dia” já tirava o cliente de lá. Agora ela conversa com ele ali mesmo, e a etiqueta só sai quando ele volta a tratar da mudança.',
    list: [
      [
        'i-lucide-message-circle',
        '“Oi”, “ainda não sei a data”: a Isabela responde e o cliente continua em Arquivados',
      ],
      [
        'i-lucide-clipboard-list',
        'Pediu orçamento, mandou a lista ou a data: vai para Primeiro contato. Se já tinha o valor e perguntou de seguro ou pagamento, por exemplo, vai para Orçamento feito',
      ],
      [
        'i-lucide-handshake',
        'Já tinha o valor e quer fechar, negociar ou mandou documento: vai para Caio Atenção',
      ],
      [
        'i-lucide-moon',
        '“Obrigado”, figurinha, “já fechei com outra” ou “me tira da lista”: fica em Arquivados, sem resposta',
      ],
    ],
  },
  {
    icon: 'i-lucide-user-round',
    title: 'E se eu estiver conversando com ele?',
    body: 'Se você escreveu para um cliente arquivado, a Isabela espera 20 minutos antes de responder por você. Se ninguém responder em 30 minutos, ou se a conversa ficar longa demais sem ele falar da mudança, ele volta para a lista do atendimento.',
  },
];

const profile = focus => ({ scene: 'profile', focus });
const driver = focus => ({ scene: 'driver', focus });
const line = at => `.do__switches li:nth-child(${at})`;
const turnOn = at => ({
  press: `${line(at)} [role="switch"]`,
  unless: `${line(at)} [aria-checked="true"]`,
});
const DRIVER_OFFER = [
  {
    icon: 'i-lucide-truck',
    demo: profile('.rotta-driver-button'),
    act: { press: '.rotta-driver-button' },
    title: 'O frete pronto para mandar ao motorista',
    body: 'Abra a conversa e clique no nome do cliente, no alto. Junto dos dados dele está este botão, que abre uma janela só do motorista.',
  },
  {
    icon: 'i-lucide-hand-coins',
    demo: driver('.do__team'),
    act: { press: '#do-driver-value', write: '3.500,00' },
    title: 'Você escolhe quanto pagar',
    body: 'Em cima fica o que o cliente paga. Embaixo, digite o valor do motorista: aparece na hora quanto fica para a Rotta.',
    after: 'Para o valor continuar guardado, clique em “Salvar valores”.',
  },
  {
    icon: 'i-lucide-map-pin',
    demo: driver(line(1)),
    act: turnOn(1),
    title: 'Quer mostrar os endereços?',
    body: 'Ligue este botão. A rua e o bairro entram no texto, sempre sem o número da casa.',
  },
  {
    icon: 'i-lucide-message-square-text',
    demo: driver('.do__bubble'),
    title: 'O texto se escreve sozinho',
    body: 'É exatamente isto que o motorista vai ler. O nome do cliente e o valor que ele paga nunca aparecem aqui.',
  },
  {
    icon: 'i-lucide-refresh-cw',
    demo: profile('.rp-tile--cube'),
    act: { press: '.rp-tile__again', unless: '.rp-tile__note' },
    title: 'Dúvida na cubagem? Recalcule',
    body: 'A IA mede cada item da lista de novo, até os que não estão na tabela de medidas. Vale sempre o maior número, para o caminhão nunca sair pequeno.',
  },
];

const DRIVER_WINDOW = [
  {
    icon: 'i-lucide-app-window',
    demo: profile('.rotta-driver-button'),
    act: { press: '.rotta-driver-button' },
    title: 'O motorista ganhou uma janela só dele',
    body: 'Tudo o que é do motorista saiu do meio do perfil e veio para este botão, junto dos dados do cliente.',
  },
  {
    icon: 'i-lucide-users',
    demo: driver(line(2)),
    act: turnOn(2),
    title: 'O motorista também pode levar os ajudantes',
    body: 'O botão aparece quando a mudança tem ajudantes. Ligue e o texto passa a oferecer duas opções de valor.',
  },
  {
    icon: 'i-lucide-hand-coins',
    demo: driver('.do__pay--helpers'),
    before: stage => {
      if (!stage?.querySelector('.do__pay--helpers'))
        stage?.querySelector(`${line(2)} [role="switch"]`)?.click();
    },
    act: { press: '#do-helpers-value', write: '4.300,00' },
    title: 'O valor com ajudantes vai aqui',
    body: 'Digite o valor total: o transporte mais os ajudantes. O texto já explica que ele contrata os ajudantes ou faz a vez de um deles.',
  },
  {
    icon: 'i-lucide-copy',
    demo: driver('.do__copy'),
    title: 'Copie o texto inteiro em um clique',
    body: 'O botão fica sempre à vista, embaixo do texto. Depois é só colar na conversa com o motorista.',
  },
];

const LOW_PRICE = [
  {
    icon: 'i-lucide-triangle-alert',
    demo: profile('.rp-lowprice'),
    before: stage => {
      if (!stage?.querySelector('.rp-lowprice'))
        stage?.querySelector('.rp-tile__again')?.click();
    },
    title: 'O chat avisa se o preço ficou baixo',
    body: 'Se a cubagem recalculada subir tanto que muda a faixa de preço, este aviso aparece com a diferença aproximada. O valor do cliente não muda sozinho.',
    after:
      'Contrato ainda aberto: confira o preço antes de fechar. Já assinado: leve em conta no valor do motorista.',
  },
];

const VISUAL_TOUR = [
  {
    target: inMenu('.rotta-news-trigger'),
    title: 'As novidades agora aparecem na tela',
    body: 'O chat abre o lugar da mudança, circula, aponta e mostra o clique. Os clientes desses exemplos são inventados.',
    after: 'Para ver qualquer uma de novo, abra Novidades e escolha.',
    fallback: 'No celular, abra o menu. Novidades fica no fim dele.',
  },
];

const CREW_NOTICE = [
  {
    demo: { scene: 'crew', focus: '.cal-crew' },
    icon: 'i-lucide-users',
    title: 'Ajudantes: uma pergunta por cliente',
    body: 'O aviso agora mostra junto tudo o que falta contratar na coleta e na entrega. Antes eram até 4 perguntas para a mesma mudança.',
    after: 'Contratou só uma parte? Clique em Contratei na linha dela.',
  },
  {
    demo: { scene: 'crew', focus: '[data-act="all"]' },
    icon: 'i-lucide-circle-check',
    title: 'Contratou todo mundo?',
    body: 'Um clique em Já contratei tudo responde por todas as linhas daquele cliente. Dá para desfazer por alguns segundos.',
  },
  {
    demo: { scene: 'crew', focus: '[data-act="later"]' },
    icon: 'i-lucide-clock-3',
    title: 'O Ainda não dura mais',
    body: 'O cliente inteiro some do aviso e só volta na manhã seguinte, junto com os outros. No dia da mudança, quem clica de manhã é lembrado mais uma vez, às 14h.',
    after:
      'O número ao lado de Calendário continua mostrando quanto falta contratar.',
  },
];
const PERSON_NOTICE = [
  {
    demo: { scene: 'person', focus: '.person-chip' },
    icon: 'i-lucide-bell',
    title: 'Quem ainda espera uma pessoa',
    body: 'O cliente que está em Caio Atenção e ainda não teve resposta ganha este aviso na lista de conversas, com o motivo.',
    after: 'Abrir ou ler a conversa não tira o aviso.',
  },
  {
    demo: { scene: 'person', focus: '.person-bar' },
    icon: 'i-lucide-message-circle',
    title: 'O mesmo aviso dentro da conversa',
    body: 'Ele fica acima do campo de mensagem. Responda o cliente e o aviso sai sozinho, na hora.',
    after:
      'Resposta da Isabela não conta, e “só um momento” também não: o cliente continua esperando.',
  },
  {
    demo: { scene: 'person', focus: '.person-bar__actions' },
    icon: 'i-lucide-phone',
    title: 'Resolveu por telefone?',
    body: 'Clique em Já resolvi e o aviso sai. Nos três pontinhos dá para tirar também a etiqueta Caio Atenção.',
    after: 'Se o cliente pedir outra coisa depois, o aviso volta.',
  },
];
const CLOSING_NOTICE = [
  {
    target: inMenu('a[href$="/label/caio-atencao"]'),
    fallback: 'No celular, abra o menu e toque em Caio Atenção.',
    icon: 'i-lucide-handshake',
    title: 'O WhatsApp do Caio só toca para fechar',
    body: 'Quando um cliente quer fechar, o Caio recebe no celular dele o nome, a etiqueta, a rota, o valor e o que o cliente escreveu.',
    after:
      'Os outros motivos, como dúvida ou desconto, continuam aparecendo aqui em Caio Atenção.',
  },
];
const FASTER_CHAT = [
  {
    target: inMenu('a[href$="/calendario"]'),
    fallback: 'No celular, abra o menu e toque em qualquer tela.',
    icon: 'i-lucide-gauge',
    title: 'O chat ficou mais rápido',
    body: 'Ele abre mais depressa e as telas do menu, como o Calendário, trocam com menos espera. Nada mudou de lugar.',
    after:
      'Se você trocar de tela no meio de uma mensagem, o que já digitou continua salvo na conversa.',
  },
];
const MORE_COLORS = [
  {
    target: inMenu('[data-testid="rotta-theme-trigger"]'),
    fallback: 'No celular, abra o menu: Cores fica na parte de baixo.',
    icon: 'i-lucide-palette',
    title: 'Agora dá para usar qualquer cor',
    body: 'Clique em Cores e depois em Personalizada. No fim de cada linha há uma rodinha colorida: ela abre dezenas de tons e também deixa escolher qualquer cor.',
    after:
      'A cor vale só para você. O texto se ajusta sozinho para dar para ler.',
  },
  {
    demo: { scene: 'person', focus: '.person-bar' },
    icon: 'i-lucide-bell',
    title: 'O aviso cabe em uma linha',
    body: 'O aviso de quem espera uma pessoa ficou em uma linha só e não cobre mais a conversa. Passe o mouse em cima para ler o motivo inteiro.',
  },
  {
    target: inMenu('[data-testid="rotta-credits-trigger"]'),
    fallback: 'No celular, abra o menu: Créditos fica na parte de baixo.',
    icon: 'i-lucide-battery-medium',
    title: 'Créditos em porcentagem',
    body: 'Para a equipe, os créditos da IA aparecem em porcentagem. Verde está tranquilo; quando ficar vermelho, avise o Kelvin.',
  },
  {
    icon: 'i-ph-trash-fill',
    title: 'Quem desiste vai sozinho para Arquivados',
    body: 'A IA entende muito mais jeitos de dizer não, como “já confirmei com outra transportadora”, com a Isabela ligada ou desligada.',
    list: [
      'Se você estiver atendendo, ela espera 15 minutos antes de arquivar.',
      'Se o cliente não foi claro e ninguém respondeu, ela pergunta uma vez.',
      'A Isabela também passou a saber de contrato expirado, assinatura e pagamento.',
    ],
  },
];

const REFUSALS_AGAIN = [
  {
    target: inMenu('a[href$="/archived/conversations"]'),
    fallback: 'No celular, abra o menu e toque em Arquivados.',
    icon: 'i-lucide-archive',
    title: 'Nenhuma recusa fica para trás',
    body: 'Quando um cliente recusa, a IA lê a conversa antes de arquivar. Se ela estiver fora do ar na hora, o chat agora tenta de novo a cada 10 minutos, por até 6 horas.',
    after:
      'Você não precisa fazer nada. “Vendi tudo” e “meu irmão vai levar” também passaram a ser lidos.',
  },
];

const PHONE_APP = [
  {
    target: inMenu('[data-testid="rotta-app-trigger"]'),
    fallback: 'No celular, abra o menu: Instalar o app fica na parte de baixo.',
    icon: 'i-lucide-smartphone',
    title: 'O chat agora é um aplicativo',
    body: 'Toque em Instalar o app para colocar o RottaChat na tela do seu celular, Android ou iPhone. O passo a passo aparece na hora.',
    after:
      'No computador aparece um código: aponte a câmera do celular para ele.',
  },
  {
    icon: 'i-lucide-bell-ring',
    title: 'Avisos mesmo com o chat fechado',
    body: 'Abra o RottaChat pelo ícone novo, entre com a sua conta e toque em Ligar avisos.',
    list: [
      'Você escolhe: só quando o cliente precisar de uma pessoa, ou todas as mensagens.',
      'Tocar no aviso abre direto a conversa.',
      'No iPhone, os avisos só funcionam no app instalado.',
    ],
  },
];

const NEW_NAME = [
  {
    demo: { scene: 'app-icon', focus: '.aid__app' },
    icon: 'i-lucide-sparkles',
    title: 'O chat agora se chama RottaChat',
    body: 'Mudou o nome e o ícone. As conversas, os clientes, a sua conta e o endereço continuam os mesmos.',
  },
  {
    target: inMenu('[data-testid="rotta-app-trigger"]'),
    fallback: 'No celular, abra o menu: o aplicativo fica na parte de baixo.',
    icon: 'i-lucide-smartphone',
    title: 'Para ver o ícone novo no iPhone',
    body: 'O iPhone guarda o ícone antigo. Para trocar:',
    list: [
      ['i-lucide-trash-2', 'Segure o ícone antigo e toque em Remover App'],
      [
        'i-lucide-square-plus',
        'Abra o chat no Safari, toque em Compartilhar e em Adicionar à Tela de Início',
      ],
      ['i-lucide-bell-ring', 'Entre com a sua conta e ligue os avisos de novo'],
    ],
    after: 'Nenhuma conversa se perde. No Android a troca costuma vir sozinha.',
  },
];

const FREE_PHONE = [
  {
    demo: { scene: 'phone-list', focus: '.psd__pill' },
    icon: 'i-lucide-bell',
    title: 'No celular, os avisos ficam aqui embaixo',
    body: 'Eles cobriam a busca e os botões. Agora são um botão pequeno: toque para ver, e em Fechar avisos para guardar.',
    after:
      'Dentro da conversa eles não aparecem. No computador continuam no canto.',
  },
  {
    demo: { scene: 'phone-talk', focus: '.psd__box' },
    icon: 'i-lucide-message-circle',
    title: 'Mais espaço para ler a conversa',
    body: 'No celular, o campo de mensagem ficou mais baixo. Ele cresce enquanto você escreve.',
    list: [
      ['i-lucide-mic', 'O microfone e o enviar ficam lado a lado, à direita'],
      ['i-lucide-tag', 'Para ver todas as etiquetas, deslize-as com o dedo'],
    ],
    after:
      'No computador, arrumamos a busca do menu, as etiquetas cortadas e os campos do Mapa.',
  },
];

const SIGNING_VIDEO = [
  {
    demo: { scene: 'signing', focus: '.fin-btn.is-good' },
    icon: 'i-lucide-clapperboard',
    title: 'Vídeo que ensina a assinar',
    body: 'Enviou o contrato? Na janela dele, clique em Pôr mensagem e vídeo. O texto e o vídeo ficam juntos no campo de mensagem.',
    list: [
      ['i-lucide-message-square-text', 'Só a mensagem: vai sem o vídeo'],
      ['i-lucide-play', 'Só o vídeo: para quem já recebeu a mensagem'],
    ],
    after: 'Nada sai sozinho. Você confere e clica em enviar.',
  },
  {
    demo: { scene: 'signing', focus: '.notice__poster' },
    icon: 'i-lucide-play',
    title: 'Assista antes de mandar',
    body: 'Clique no vídeo para ver o que o cliente recebe. Ele tem 1 minuto e meio e mostra cada passo, até o código de segurança.',
    list: [
      [
        'i-lucide-clapperboard',
        'Na conversa, a linha que avisa que o contrato foi enviado também tem o botão do vídeo',
      ],
      [
        'i-lucide-plus',
        'O cliente travou em outro momento? Clique no + do campo de mensagem e escolha Vídeo: como assinar',
      ],
    ],
  },
];

const SIGN_OUT = [
  {
    target: inMenu('[data-testid="rotta-app-trigger"]'),
    fallback: 'No celular, abra o menu: Avisos do app fica na parte de baixo.',
    icon: 'i-lucide-bell-off',
    title: 'Saiu da conta, os avisos param',
    body: 'Quando você sai da sua conta, aquele celular ou computador deixa de mostrar as mensagens dos clientes.',
    after:
      'Entrou de novo com a sua conta? Os avisos voltam sozinhos. Outra pessoa no mesmo aparelho não recebe os seus.',
  },
];

const GROUP_BY_LOGIN = [
  {
    demo: { scene: 'group', focus: '.rg-person:last-child' },
    icon: 'i-lucide-truck',
    title: 'O número do motorista já vem junto',
    body: 'Se o motorista já está no frete, o WhatsApp dele aparece sozinho no inventário e no grupo. Antes a tela dizia que ele estava sem WhatsApp.',
    after: 'Se faltar mesmo, vai aparecer “falta o número”.',
  },
  {
    demo: { scene: 'group', focus: '.rotta-group__who' },
    icon: 'i-lucide-user-check',
    title: 'O grupo já sai no seu nome',
    body: 'O chat sabe quem está criando o grupo pelo login e escreve a mensagem no nome certo. Não precisa mais escolher.',
  },
];

const ONE_CLICK_ALL = [
  {
    target: inMenu('.rotta-nav-header[title="Conversas"]'),
    fallback: 'No celular, abra o menu: Conversas é o primeiro item.',
    icon: 'i-lucide-messages-square',
    title: 'Conversas já abre todas',
    body: 'Clique em Conversas para ver todas as conversas. O item Todas as conversas saiu do menu, porque era repetido.',
    after:
      'As etapas continuam embaixo. A setinha ao lado esconde e mostra a lista.',
  },
];

const DOCUMENTS_IN_CHAT = [
  {
    demo: { scene: 'doc-check', focus: '.doc-steps' },
    icon: 'i-lucide-file-signature',
    title: 'Contrato, inventário e ordem de serviço sem sair do chat',
    body: 'Agora tudo é feito aqui, em 4 etapas: conferir, ver o PDF, enviar e acompanhar. O que você salva aparece no hub na hora.',
    list: [
      [
        'i-lucide-id-card',
        'Contrato: nas opções do documento que o cliente mandou, clique em Fazer contrato',
      ],
      [
        'i-lucide-truck',
        'Inventário e ordem de serviço: clique neles na trilha do cliente fechado',
      ],
    ],
  },
  {
    demo: { scene: 'doc-check', focus: '.doc-check__card' },
    icon: 'i-lucide-list-checks',
    title: 'Confira os dados',
    body: 'O chat já preenche com a conversa e com o documento do cliente. Se algo estiver errado, corrija no próprio campo.',
    list: [
      ['i-lucide-circle-check', 'Verde: confirmado'],
      ['i-lucide-circle-alert', 'Amarelo: confira com o cliente'],
      ['i-lucide-circle-x', 'Vermelho: precisa preencher para seguir'],
    ],
    after: 'Depois você vê o PDF pronto, igual ao que vai para assinar.',
  },
  {
    demo: { scene: 'doc-send', focus: '.doc-send__people' },
    icon: 'i-lucide-send',
    title: 'Veja quem recebe e envie',
    body: 'Confira o nome e o WhatsApp de quem assina e escolha o prazo. Depois é só clicar em Enviar para assinatura.',
  },
  {
    demo: { scene: 'doc-track', focus: '.doc-track' },
    icon: 'i-lucide-circle-check',
    title: 'Acompanhe até chegar',
    body: 'Cada passo aparece na tela até o link chegar no WhatsApp. Se algo falhar, o chat mostra o motivo e o botão para tentar de novo.',
    after: 'O hub continua funcionando do mesmo jeito, se você preferir.',
  },
];

const ONE_CLICK_SOLVED = [
  {
    demo: { scene: 'person', focus: '.person-bar__actions .is-main' },
    icon: 'i-lucide-check',
    title: 'Já resolvi agora some com um clique',
    body: 'Antes o botão abria um menu, e o aviso ficava na tela. Agora ele sai na hora, para toda a equipe.',
    after: 'Clicou sem querer? O botão Desfazer fica ali por 8 segundos.',
  },
  {
    demo: { scene: 'person', focus: '.person-bar__menu' },
    icon: 'i-lucide-ellipsis',
    title: 'Tirar também a etiqueta',
    body: 'Clique nos três pontinhos e escolha Tirar o aviso e a etiqueta. Assim o cliente sai de Caio Atenção.',
  },
];
const NEW_TOTAL = [
  {
    demo: { scene: 'total', focus: '.fin-total__fields' },
    icon: 'i-lucide-pencil',
    title: 'O valor total agora pode mudar',
    body: 'Abra o Financeiro do cliente e clique em Alterar, ao lado do Valor total. Escreva o novo valor e, se quiser, o motivo.',
  },
  {
    demo: { scene: 'total', focus: '.fin-split' },
    icon: 'i-lucide-split',
    title: 'O que já foi pago não muda',
    body: 'A diferença vai só para as parcelas que ainda faltam. Confira a divisão aqui antes de salvar.',
    after:
      'O valor muda também no hub. O contrato já assinado continua como está.',
  },
];
const SAFER_DOCUMENTS = [
  {
    demo: { scene: 'doc-check', focus: '.paper-new' },
    icon: 'i-lucide-paperclip',
    title: 'Documento do cliente direto do computador',
    body: 'O cliente mandou o RG ou a CNH por fora da conversa? Clique em Escolher arquivo, ou arraste a foto ou o PDF até aqui.',
    list: [
      [
        'i-lucide-message-circle',
        'Pegar da conversa: o que ele mandou no chat',
      ],
      ['i-lucide-folder-open', 'Escolher arquivo: o que está no seu aparelho'],
    ],
  },
  {
    demo: { scene: 'doc-send', focus: '.doc-send__people' },
    icon: 'i-lucide-shield-check',
    title: 'O chat confere mais antes de enviar',
    body: 'Ele avisa quando algo pode dar problema e espera você conferir.',
    list: [
      ['i-lucide-map-pin', 'Endereço sem número'],
      ['i-lucide-id-card', 'CNH que vence antes da coleta ou CPF errado'],
      ['i-lucide-wallet', 'Motorista recebendo mais do que o cliente paga'],
    ],
    after:
      'Documento vencido: se o valor, o endereço ou a lista mudou, faça um novo. O chat não reenvia o antigo.',
  },
];
const TOTAL_FROM_PROFILE = [
  {
    demo: { scene: 'profile', focus: '.rp-tile--freight' },
    icon: 'i-lucide-wallet',
    title: 'O valor da mudança também muda pelo perfil',
    body: 'O cliente incluiu itens depois do contrato? Escreva o novo valor no perfil. O chat pergunta se é para salvar e mostra como ficam as parcelas.',
    list: [
      ['i-lucide-check', 'O que já foi pago não muda'],
      ['i-lucide-split', 'A diferença vai para a coleta e a entrega'],
      ['i-lucide-file-check', 'O contrato assinado continua como está'],
    ],
    after:
      'Ao salvar, o valor muda no perfil, no Financeiro e no hub ao mesmo tempo.',
  },
];
const ASK_BIG_CHANGE = [
  {
    demo: { scene: 'total-far', focus: '.fin-far' },
    // The first click only asks: it is what the step shows.
    before: root => {
      if (!root?.querySelector('.fin-far'))
        root?.querySelector('.fin-total .is-main')?.click();
    },
    icon: 'i-lucide-shield-check',
    title: 'Valor muito diferente? O chat pergunta de novo',
    body: 'Se o novo total for muito maior ou muito menor que o atual, aparece um aviso amarelo. Confira o número antes de salvar.',
    list: [
      ['i-lucide-triangle-alert', 'Evita um zero a mais ou a menos'],
      ['i-lucide-check', 'Está certo? Clique em Sim, salvar'],
      ['i-lucide-pencil', 'Está errado? Corrija o número no campo'],
    ],
    after: 'Vale no Financeiro e no perfil. Mudanças pequenas salvam direto.',
  },
];
const SENDING_CONTRACT = [
  {
    icon: 'i-lucide-bell-ring',
    target: inMenu('a[href$="/label/caio-atencao"]'),
    title: 'Mandou os dados do contrato? Vai para o Caio',
    body: 'Quando pedimos o endereço ou o documento para o contrato e o cliente manda, ou diz que vai mandar, ele entra sozinho em Caio Atenção.',
    list: [
      ['i-lucide-map-pin', 'Mandou o endereço completo'],
      ['i-lucide-id-card', 'Mandou o CPF ou o documento'],
      ['i-lucide-clock', 'Disse "chegando em casa eu mando"'],
    ],
    after:
      'Antes, só o endereço não chamava ninguém e um cliente ficou esperando.',
    fallback: 'No celular, abra o menu e toque em Caio Atenção.',
  },
];

const NEW_MOVE = [
  {
    demo: { scene: 'move-bar', focus: '.move-bar__new' },
    icon: 'i-lucide-truck',
    title: 'O cliente vai mudar de novo?',
    body: 'Abra o contrato, a ordem de serviço ou o inventário dele e clique em Novo transporte.',
  },
  {
    demo: { scene: 'move-new', focus: '.move-ask__option.is-on' },
    icon: 'i-lucide-file-plus-2',
    title: 'Novo transporte: nada é apagado',
    body: 'O chat e o hub abrem tudo em branco para o novo transporte. O anterior fica guardado, com documentos e pagamentos.',
    list: [
      [
        'i-lucide-calendar-days',
        'Confira desde que dia a conversa fala do novo transporte',
      ],
      ['i-lucide-undo-2', 'Clicou sem querer? Use Desfazer o novo'],
    ],
  },
  {
    demo: { scene: 'move-clear', focus: '.move-ask__docs' },
    icon: 'i-lucide-file-x-2',
    title: 'Só quer refazer os documentos?',
    body: 'Escolha a segunda opção e marque o que apagar. O transporte continua o mesmo, com valor, datas e pagamentos.',
    after:
      'Se o cliente já assinou, ele vai precisar assinar de novo. O chat pede para você confirmar isso antes.',
  },
  {
    demo: { scene: 'move-two', focus: '.move-bar__list' },
    icon: 'i-lucide-arrow-left-right',
    title: 'Veja o transporte anterior quando quiser',
    body: 'Clique no 1º ou no 2º transporte para trocar os documentos que aparecem na tela.',
  },
];

const BETTER_DOCUMENTS = [
  {
    demo: { scene: 'doc-check', focus: '.paper' },
    icon: 'i-lucide-scan-text',
    title: 'Veja o documento e o que foi lido nele',
    body: 'Cada documento aparece com a foto e os dados lidos ao lado. Clique na foto para ver em tamanho grande.',
    list: [
      ['i-lucide-circle-check', 'Verde: igual ao cadastro'],
      ['i-lucide-circle-alert', 'Amarelo: diferente. Clique em Usar este'],
    ],
  },
  {
    demo: { scene: 'doc-who', focus: '.person' },
    icon: 'i-lucide-user-check',
    title: 'O nome de quem assina é conferido sozinho',
    body: 'Ao ver o PDF, o chat compara o nome e o CPF com o documento. No PDF aparece o lugar exato onde cada pessoa vai assinar.',
  },
  {
    demo: { scene: 'doc-send', focus: '.copies' },
    icon: 'i-lucide-mail',
    title: 'E-mails de cópia ficam guardados',
    body: 'Escreva o e-mail uma vez e ele fica pronto para os próximos envios. No inventário, o cliente e o motorista já recebem juntos.',
    after: 'Agora um clique em Enviar para assinatura já envia.',
  },
  {
    demo: { scene: 'doc-track', focus: '.doc-track__road' },
    icon: 'i-lucide-route',
    title: 'Acompanhe o envio ao vivo',
    body: 'O caminho mostra cada passo até o WhatsApp e quem já assinou. A mensagem para o cliente aparece pronta na mesma tela.',
  },
  {
    demo: { scene: 'notes', focus: '.ns__notes' },
    icon: 'i-lucide-bell',
    title: 'Avisos diferentes para cada assunto',
    body: 'Na conversa, dinheiro tem uma moeda, contrato tem uma folha e data tem um calendário. Fica fácil saber o que aconteceu.',
  },
];

const TIDY_SCREENS = [
  {
    demo: { scene: 'doc-track', focus: '.road' },
    icon: 'i-lucide-route',
    title: 'O envio aparece na hora do clique',
    body: 'Clicou em Enviar para assinatura, o caminho já abre e mostra o que está acontecendo. Se algo impedir o envio, a tela volta e diz o motivo.',
    after:
      'Na conversa, fotos e vídeos com legenda ficaram do tamanho certo, sem faixa vazia ao lado.',
  },
];

const GAVE_UP = [
  {
    demo: { scene: 'gone-button', focus: '.fin-window__leave .fin-btn' },
    icon: 'i-lucide-ban',
    title: 'O cliente fechou e depois desistiu?',
    body: 'Abra o Financeiro dele e clique em Cliente desistiu, no fim da tela. O mesmo botão está na janela do contrato.',
  },
  {
    demo: { scene: 'gone-ask', focus: '.cancel-ask__money' },
    icon: 'i-lucide-wallet',
    title: 'Diga o motivo e o que fazer com o sinal',
    body: 'Se o cliente já pagou, o chat conta os dias úteis até a coleta e mostra o que o contrato diz. Quem decide é você.',
    list: [
      ['i-lucide-calendar-x-2', 'O frete sai das cobranças e do Calendário'],
      ['i-lucide-link-2-off', 'O documento sem assinatura é cancelado'],
      ['i-lucide-archive', 'A conversa vai para Arquivados'],
    ],
  },
  {
    demo: { scene: 'gone-done', focus: '.cancel-ask__message' },
    icon: 'i-lucide-message-square-text',
    title: 'A mensagem fica pronta, nada sai sozinho',
    body: 'Clique em Pôr no campo de mensagem, confira e envie. Quando fizer o Pix, volte aqui e clique em Já devolvi.',
    after:
      'Se o cliente voltar atrás, use Reativar frete: tudo volta como estava. Documento cancelado precisa ser enviado de novo.',
  },
];
const LEAVES_WITH_ANSWER = [
  {
    demo: { scene: 'person-done', focus: '.ns__line.is-ours' },
    icon: 'i-lucide-message-circle-reply',
    title: 'Respondeu, o aviso some sozinho',
    body: 'O aviso Precisa de uma pessoa sai na hora em que você responde o cliente. Ele não pergunta mais se ficou resolvido.',
    after:
      'Só “bom dia” ou “um momento” não tira: o cliente ainda está esperando.',
  },
  {
    demo: { scene: 'person', focus: '.person-bar' },
    icon: 'i-lucide-bell',
    title: 'Ele não volta pelo mesmo motivo',
    body: 'Enquanto você conversa com o cliente, o aviso fica fora. Ele só volta se o cliente pedir algo novo e ficar cerca de 10 minutos sem resposta.',
    after:
      'O botão Já resolvi continua ali, para quando você resolver por telefone.',
  },
];
const STAYS_WHERE_YOU_READ = [
  {
    demo: { scene: 'reading', focus: '.ns__read' },
    icon: 'i-lucide-mouse',
    title: 'A conversa não desce mais sozinha',
    body: 'Role para cima para ler as mensagens antigas, com o mouse ou com o dedo. A tela fica parada onde você está lendo, mesmo que chegue mensagem nova.',
  },
  {
    demo: { scene: 'reading', focus: '.ns__down' },
    icon: 'i-lucide-chevron-down',
    title: 'Para voltar ao fim, clique na setinha',
    body: 'O número verde mostra quantas mensagens chegaram enquanto você lia. Quando você envia uma mensagem, a tela volta ao fim sozinha.',
  },
];

const SAME_MOVE = [
  {
    demo: { scene: 'linked', focus: '.linked__person' },
    icon: 'i-lucide-users-round',
    title: 'Uma pessoa cotou, outra veio fechar',
    body: 'Quando o cliente diz que a esposa, um amigo ou um colega já fez o orçamento, o chat liga as duas conversas. O cartão Mesma mudança mostra quem é e quanto já foi cotado.',
    list: [
      ['i-lucide-message-circle', 'Abrir conversa leva à outra pessoa'],
      ['i-lucide-file-text', 'O contrato e os pagamentos ficam com quem cotou'],
    ],
  },
  {
    demo: { scene: 'linked-doubt', focus: '.linked__actions' },
    icon: 'i-lucide-search-check',
    title: 'Na dúvida, quem decide é você',
    body: 'Se o nome ou o número não batem, aparece Conferir. Olhe as duas conversas e escolha Confirmar vínculo ou Não é a mesma. Nada é apagado.',
  },
  {
    demo: { scene: 'linked-doubt', focus: '.linked__add' },
    icon: 'i-lucide-user-plus',
    title: 'Você também pode ligar duas pessoas',
    body: 'No perfil do cliente, clique aqui e procure a outra pessoa pelo nome ou pelo número. Se ainda não há ninguém ligado, o botão se chama Outra pessoa trata desta mudança.',
  },
];

const FASTER_AUDIO = [
  {
    demo: { scene: 'audio', focus: '.ns__bubble' },
    icon: 'i-lucide-mic',
    title: 'Áudios chegam mais rápido',
    body: 'Áudio, foto e documento do cliente não ficam mais presos numa fila. Enquanto o arquivo carrega, um círculo gira ao lado do nome. Logo depois aparece o botão de ouvir.',
  },
  {
    demo: { scene: 'notes', focus: '.ns__notes' },
    icon: 'i-lucide-receipt-text',
    title: 'O comprovante marca o pagamento sozinho',
    body: 'O cliente mandou o PDF ou a foto do Pix, mesmo sem escrever nada? O chat lê, confere o valor e quem recebeu, e marca a parcela. Funciona também com a Isabela em OFF.',
    after:
      'Se algo não bater, a parcela fica como A conferir e você decide no Financeiro.',
  },
];

const SAVE_FIRST = [
  {
    demo: { scene: 'move-bar', focus: '.move-bar__new' },
    icon: 'i-lucide-truck',
    title: 'Salve o perfil antes do novo transporte',
    body: 'Se houver algo digitado e não salvo no Perfil da mudança, o chat pede para salvar antes. Assim nada do transporte anterior passa para o novo.',
    after:
      'No Follow-up, os telefones estão mais fáceis de ler e os avisos dizem o que aconteceu.',
  },
];

const NOTES_STAY = [
  {
    demo: { scene: 'notes', focus: '.ns__notes' },
    icon: 'i-lucide-bell-ring',
    title: 'Os últimos avisos aparecem ao abrir',
    body: 'Contrato assinado, pagamento e cancelamento agora aparecem sempre que você abre a conversa. Antes, o aviso mais novo podia sumir até chegar outra mensagem.',
    after:
      'O perfil da mudança também ficou mais arrumado, sem texto cortado nos valores.',
  },
];

const TRUCK_IN_3D = [
  {
    demo: { scene: 'profile', focus: '.rp-simulate' },
    icon: 'i-lucide-truck',
    title: 'Veja a mudança dentro do caminhão',
    body: 'Abra o perfil do cliente e clique em Simulação, em cima da Lista de itens. Os móveis da lista aparecem arrumados dentro do caminhão, em 3D.',
    after:
      'Pode mexer à vontade: a simulação não muda o perfil do cliente. Para sair, clique no botão vermelho.',
  },
];

const CONTRACT_READY = [
  {
    demo: { scene: 'paper', focus: '.paper-bar' },
    icon: 'i-lucide-id-card',
    title: 'O documento chegou? O botão aparece',
    body: 'Quando o cliente manda CNH, RG, CPF ou CNPJ, em PDF ou foto, o chat reconhece e já lê os dados. O botão Fazer contrato aparece aqui e embaixo do documento.',
    after:
      'Ele também fica no topo de toda conversa que ainda não tem contrato.',
  },
  {
    demo: { scene: 'doc-check', focus: '.papers' },
    icon: 'i-lucide-file-down',
    title: 'Também dá para arrastar o arquivo',
    body: 'O documento veio por outro lugar? Abra Fazer contrato e arraste a foto ou o PDF para cá. Nome, CPF e nascimento entram sozinhos.',
    after:
      'Não precisa mais esperar a IA ler a conversa. Ela lê em segundo plano e avisa se algo mudar.',
  },
  {
    demo: { scene: 'doc-check', focus: '[data-field="collectionWindow"]' },
    icon: 'i-lucide-calendar-range',
    title: 'A janela de coleta fica à vista',
    body: 'Embaixo do dia da coleta aparece a janela combinada. Se o dia estiver fora dela, o chat avisa para você confirmar com o cliente.',
    after: 'E o CEP não é mais cobrado: o endereço vale sem ele.',
  },
];
const PART_PAID = [
  {
    demo: { scene: 'part-paid', focus: '.ns__notes > :first-child' },
    icon: 'i-lucide-circle-dollar-sign',
    title: 'Pagou só uma parte? Agora aparece',
    body: 'A IA lê o comprovante mesmo com o botão em OFF. Se o valor for menor que a parcela, ela aparece como paga parcial, e a conversa mostra quanto falta.',
    after:
      'O comprovante é lido em poucos segundos. A parcela continua em aberto e, quando o restante chegar, é marcada como paga sozinha.',
  },
];
const RIGHT_PARCEL = [
  {
    demo: { scene: 'part-paid', focus: '.ns__notes > :first-child' },
    icon: 'i-lucide-badge-check',
    title: 'Parcial só quando falta mesmo',
    body: 'Quando o valor do frete mudava depois do pagamento, parte de um Pix completo podia aparecer na parcela seguinte. Agora ele fica na parcela que o cliente pagou.',
    after:
      'Se a IA marcou um parcial errado, ele sai sozinho quando ela relê a conversa. O que você registra à mão não muda.',
  },
];
const RECEIPTS = [
  {
    demo: { scene: 'receipts', focus: '.fin-receipts button' },
    icon: 'i-lucide-receipt',
    title: 'O comprovante fica na parcela',
    body: 'No Financeiro, cada parcela mostra o comprovante que o cliente mandou, em foto ou PDF. Clique nele para abrir em tamanho grande.',
    after:
      'Dali você também baixa o arquivo ou vai até a mensagem na conversa.',
  },
];
const SERVICES_OUT = [
  {
    demo: { scene: 'doc-check', focus: '.svr' },
    icon: 'i-lucide-wrench',
    title: 'Tire ou coloque serviços no contrato',
    body: 'O cliente mudou de ideia? Em Serviços, mude os ajudantes, tire um móvel no X ou use “Tirar todos os serviços”. O chat pergunta antes de mudar.',
    list: [
      ['i-lucide-shield-check', 'Nada muda com um clique sem querer'],
      ['i-lucide-refresh-cw', 'O que você tirar não volta mais'],
    ],
    after:
      'Dá para fazer o mesmo pelo perfil do cliente, também na parte Serviços.',
  },
  {
    demo: { scene: 'profile', focus: '.rp-tile--freight' },
    icon: 'i-lucide-wallet',
    title: 'Mudou o valor? O contrato acompanha',
    body: 'Escreva o novo valor no perfil e clique em “Salvar perfil”. O contrato que ainda não foi enviado já abre com esse valor. E o valor mudado no contrato vai para o perfil.',
    after:
      'Tirar serviço não muda o preço sozinho. Confira o valor antes de enviar.',
  },
];
const GOES_ON = [
  {
    demo: { scene: 'linked-next', focus: '.linked__person' },
    icon: 'i-lucide-arrow-right-left',
    title: 'O cliente passou outro número?',
    body: 'Quando ele escreve “podem falar com meu marido neste número”, a Isabela liga as duas conversas e chama a pessoa sozinha. O orçamento, a lista e o que já foi conversado vão junto.',
    list: [
      ['i-lucide-badge-dollar-sign', 'Nada mudou: vale o mesmo valor'],
      [
        'i-lucide-calculator',
        'Mudou a lista: vira recálculo, com o valor antigo',
      ],
      [
        'i-lucide-file-search',
        'Encaminhou nosso orçamento: o chat acha de quem é',
      ],
    ],
    after:
      'Se a IA estiver desligada na conversa, ela só liga as duas. Chamar fica com você.',
  },
  {
    demo: { scene: 'linked-done', focus: '.linked__person' },
    icon: 'i-lucide-tags',
    title: 'A etiqueta vai com quem continua',
    body: 'Quem segue com a mudança fica com a etapa e sempre com Caio Atenção. A etapa sai da outra pessoa, para ninguém receber cobrança em dobro.',
    after:
      'Se o número era engano, tudo volta sozinho e a Isabela pede o número certo.',
  },
];
const LINK_ROAD = [
  {
    demo: { scene: 'linked-next', focus: '.road' },
    icon: 'i-lucide-list-checks',
    title: 'Acompanhe o vínculo passo a passo',
    body: 'No perfil do cliente, o cartão Mesma mudança mostra ao vivo o que já foi levado de uma conversa para a outra. Se uma parte falhar, aparece Tentar de novo.',
  },
  {
    demo: { scene: 'linked-done', focus: '.road__brief' },
    icon: 'i-lucide-sparkles',
    title: 'A IA lê as duas conversas',
    body: 'Ela junta o que cada pessoa falou, até em áudio, e escreve um resumo só. A Isabela usa esse resumo para responder sem perguntar tudo de novo.',
  },
  {
    demo: { scene: 'linked-next', focus: '.linked__add' },
    icon: 'i-lucide-user-plus',
    title: 'Ligar duas pessoas à mão',
    body: 'Clique aqui e procure pelo nome ou WhatsApp. Se o número ainda não está no chat, digite com DDD: o chat liga os dois e a Isabela chama a pessoa.',
  },
];
const DRIVER_VALUE = [
  {
    demo: { scene: 'doc-driver', focus: '[data-field="driverCost"]' },
    icon: 'i-lucide-hand-coins',
    title: 'O inventário pede o valor do motorista',
    body: 'Ao fazer o inventário, diga quanto o motorista vai receber. Sem esse valor, o PDF não é feito. Se ele já estiver no perfil, vem preenchido.',
    after: 'O valor não sai no inventário e o cliente nunca vê.',
  },
  {
    demo: { scene: 'pass', focus: '.dv' },
    icon: 'i-lucide-pencil',
    title: 'Mudou o valor? Troque em qualquer lugar',
    body: 'Clique no lápis ao lado do valor, digite e salve. Não precisa mais ir até o perfil.',
    list: [
      ['i-lucide-panels-top-left', 'No topo desta janela'],
      ['i-lucide-wallet', 'No Financeiro, em Motorista e equipe'],
      ['i-lucide-user-round', 'No perfil e no resumo do frete'],
      ['i-lucide-users', 'No grupo do WhatsApp'],
    ],
    after:
      'Muda em um, muda em todos. Se o grupo já existe, o chat dá o nome novo pronto para copiar.',
  },
  {
    demo: { scene: 'doc-driver', focus: '.papers' },
    icon: 'i-lucide-scan-text',
    title: 'Documentos lidos em segundos',
    body: 'A CNH, o documento do veículo e a ANTT são lidos bem mais rápido. O CPF só é aceito quando o número é válido, e o RG não entra mais no lugar dele.',
    after:
      'Se aparecer “Usar este” ao lado de um dado, compare com a imagem antes de trocar.',
  },
];
const LAST_PAYMENT = [
  {
    demo: { scene: 'finish-pop', focus: '[data-act="finish"]' },
    icon: 'i-lucide-badge-check',
    title: 'Pagou tudo? O chat pergunta na hora',
    body: 'Quando o 3º pagamento é marcado, abre a pergunta: o frete já foi concluído? Um clique em “Sim, finalizar” troca a etiqueta para Finalizados.',
    after:
      'Confira a entrega antes. Clicou sem querer? Use “Desfazer”, que aparece na hora.',
  },
  {
    demo: { scene: 'finish-pop', focus: '[data-act="later"]' },
    icon: 'i-lucide-clock-3',
    title: 'Ainda está na estrada? “Ainda não”',
    body: 'Nada muda, e o chat pergunta de novo depois do dia da entrega. Sem dia marcado, ele pergunta amanhã.',
  },
];
const NO_CONTRACT = [
  {
    target: inMenu('a[href$="/label/caio-atencao"]'),
    fallback: 'No celular, abra o menu: Caio Atenção fica nas etiquetas.',
    icon: 'i-lucide-file-warning',
    title: 'Mandou os dados e não tem contrato',
    body: 'Se esse cliente escrever, ele vai para Caio Atenção na hora, mesmo que esteja em Arquivados. O motivo diz desde quando ele espera.',
    after:
      'Faltando 3 dias para a coleta, o chat chama o Caio mesmo que o cliente não escreva.',
  },
  {
    target: inMenu('a[href$="/label/arquivado"]'),
    fallback: 'No celular, abra o menu: Arquivados fica nas etiquetas.',
    icon: 'i-lucide-archive',
    title: 'Antes de arquivar, avise o cliente',
    body: 'Quem mandou os dados acha que está fechado. Se ele for arquivado sem contrato, aparece um aviso dentro da conversa.',
    after:
      'A Isabela também não diz mais que a coleta está marcada quando não existe contrato.',
  },
];
const CAIO_WAITING = [
  {
    target: inMenu('a[href$="/label/caio-atencao"]'),
    fallback: 'No celular, abra o menu: Caio Atenção fica nas etiquetas.',
    icon: 'i-lucide-alarm-clock',
    title: 'O Caio sabe quem está esperando',
    body: 'Quem está em Caio Atenção sem resposta vai para o WhatsApp do Caio, com o tempo exato de espera e o link da conversa.',
    after:
      'O aviso sai depois de 1 hora, de 4 horas e às 8h da manhã. Quando a equipe responde o cliente, ele sai da lista.',
  },
];
const STOP_ASKING = [
  {
    demo: { scene: 'sign', focus: '[data-act="stop"]' },
    icon: 'i-lucide-bell-off',
    title: 'Não quer mais cobrar? Pare o aviso',
    body: 'Clique em “Parar de cobrar” e o aviso desse documento some para toda a equipe. Nada é enviado ao cliente.',
    after:
      'Clicou sem querer? Use “Desfazer” logo em seguida. Se o documento for enviado de novo, o aviso volta.',
  },
];
const CLOSING_COMES_FIRST = [
  {
    target: inMenu('a[href$="/label/caio-atencao"]'),
    fallback: 'No celular, abra o menu: Caio Atenção fica nas etiquetas.',
    icon: 'i-lucide-handshake',
    title: 'Quer fechar? O Caio fica sabendo',
    body: 'Se o cliente já recebeu o orçamento e diz que quer fechar, ele entra em Caio Atenção mesmo com a etiqueta KELVIN.',
    after:
      'As duas etiquetas ficam juntas. Só pedir desconto ou confirmar a lista não chama o Caio.',
  },
];
const NOBODY_IS_LOST = [
  {
    demo: { scene: 'future', focus: '.fmc__when' },
    icon: 'i-lucide-calendar-clock',
    title: 'Deixou para depois, vai para Mudança futura',
    body: 'Quando o cliente diz “só no ano que vem” ou “vamos adiar”, a etiqueta muda sozinha, tenha ele recebido orçamento ou não. Vale para texto e áudio.',
    after:
      'Se ele não disser o mês, a Isabela pergunta uma vez. Com a resposta, o chat já marca quando falar com ele de novo.',
  },
  {
    target: inMenu('a[href$="/label/kelvin"]'),
    fallback:
      'No celular, abra o menu: a etiqueta KELVIN fica nas etapas do atendimento.',
    icon: 'i-lucide-hand-coins',
    title: 'Achou caro e sumiu? O Kelvin recebe',
    body: 'Se o cliente reclama do preço e não diz quanto quer pagar, o pedido vai para a calculadora depois de 2 horas sem resposta.',
    after:
      'O cartão avisa que o cliente não informou o valor. Você não precisa fazer nada.',
  },
];
const SIGNED_OUTSIDE = [
  {
    demo: { scene: 'outside', focus: '.outs__papers' },
    icon: 'i-lucide-pen-line',
    title: 'O cliente assinou pelo GOV.BR?',
    body: 'Abra o contrato dele e clique em “O cliente assinou por fora”. O chat procura o PDF na conversa e mostra se ele tem assinatura digital.',
    list: [
      ['i-lucide-file-search', 'Abra o PDF e confira antes de marcar'],
      ['i-lucide-file-text', 'Serve também para contrato assinado no papel'],
    ],
  },
  {
    demo: { scene: 'outside', focus: '.outs__actions .is-good' },
    icon: 'i-lucide-badge-check',
    title: 'Um clique e a cobrança é liberada',
    body: 'Diga como ele assinou e clique em “Marcar como assinado”. O chat para de pedir a assinatura, e o Financeiro volta a marcar os pagamentos sozinho.',
    after: 'Marcou errado? No mesmo lugar aparece “Desfazer”.',
  },
];
const RELEASE_STEPS = {
  '2026-12-23-calendario': CALENDAR_TOUR,
  '2026-12-24-ajustes': FIXES_DEC_24,
  '2026-12-24-relatos': REPORTS_TOUR,
  '2026-12-24-vencimento': DUE_DATES,
  '2026-12-24-voz-da-isabela': AFTER_QUOTE,
  '2026-12-24b-alerta': BETTER_ALERT,
  '2026-12-24e-avisos': CORNER_GUIDE,
  '2026-12-24f-orcamentos': QUOTES_GUIDE,
  '2026-12-24g-mudanca-futura': FUTURE_GUIDE,
  '2026-12-24h-novidades': CONTRACT_AND_PDF,
  '2026-12-24i-atencao': ATTENTION_AND_PDF,
  '2026-12-24j-ajustes': SAME_DAY_PDF,
  '2026-12-25a-avisos': FEWER_MISSES,
  '2026-12-25b-grupo': DRIVER_GROUP,
  '2026-12-25c-arquivados': ARCHIVED_CLIENTS,
  '2026-12-25d-motorista': DRIVER_OFFER,
  '2026-12-26a-preco': LOW_PRICE,
  '2026-12-26b-tutorial': VISUAL_TOUR,
  '2026-12-26c-motorista': DRIVER_WINDOW,
  '2026-12-26d-fechamento': CLOSING_NOTICE,
  '2026-12-26e-equipe': CREW_NOTICE,
  '2026-12-26f-pessoa': PERSON_NOTICE,
  '2026-12-26g-rapidez': FASTER_CHAT,
  '2026-12-26h-cores': MORE_COLORS,
  '2026-12-26i-recusas': REFUSALS_AGAIN,
  '2026-12-27a-app': PHONE_APP,
  '2026-12-27b-video': SIGNING_VIDEO,
  '2026-12-27c-saida': SIGN_OUT,
  '2026-12-27d-grupo': GROUP_BY_LOGIN,
  '2026-12-27e-menu': ONE_CLICK_ALL,
  '2026-12-27f-documentos': DOCUMENTS_IN_CHAT,
  '2026-12-27g-resolvi': ONE_CLICK_SOLVED,
  '2026-12-27h-total': NEW_TOTAL,
  '2026-12-27i-documentos': SAFER_DOCUMENTS,
  '2026-12-27j-valor': TOTAL_FROM_PROFILE,
  '2026-12-27k-confirmar': ASK_BIG_CHANGE,
  '2026-12-27l-fechando': SENDING_CONTRACT,
  '2026-12-27m-transporte': NEW_MOVE,
  '2026-12-27n-documentos': BETTER_DOCUMENTS,
  '2026-12-27o-visual': TIDY_SCREENS,
  '2026-12-27p-avisos': NOTES_STAY,
  '2026-12-27q-salvar': SAVE_FIRST,
  '2026-12-27r-audio': FASTER_AUDIO,
  '2026-12-27s-vinculo': SAME_MOVE,
  '2026-12-27t-rolagem': STAYS_WHERE_YOU_READ,
  '2026-12-27u-resposta': LEAVES_WITH_ANSWER,
  '2026-12-27v-desistiu': GAVE_UP,
  '2026-12-27w-simulacao': TRUCK_IN_3D,
  '2026-12-28a-etiquetas': NOBODY_IS_LOST,
  '2026-12-28b-fechar': CLOSING_COMES_FIRST,
  '2026-12-28c-parar': STOP_ASKING,
  '2026-12-28d-espera': CAIO_WAITING,
  '2026-12-28e-contrato': CONTRACT_READY,
  '2026-12-28f-sem-contrato': NO_CONTRACT,
  '2026-12-28g-concluido': LAST_PAYMENT,
  '2026-12-28h-parcial': PART_PAID,
  '2026-12-28i-servicos': SERVICES_OUT,
  '2026-12-28j-motorista': DRIVER_VALUE,
  '2026-12-29a-continua': GOES_ON,
  '2026-12-29b-roteiro': LINK_ROAD,
  '2026-12-29c-parcela': RIGHT_PARCEL,
  '2026-12-29d-comprovantes': RECEIPTS,
  '2026-12-31-rottachat': NEW_NAME,
  '2026-12-31b-celular': FREE_PHONE,
  '2027-01-01a-por-fora': SIGNED_OUTSIDE,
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
