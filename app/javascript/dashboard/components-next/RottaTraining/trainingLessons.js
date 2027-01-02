// "Integração": what a new person of the team learns, in order. Every client,
// city and value here is invented; the rules are the company's. The keys of the
// chapters are the same of Rotta::Team::Training.
//
// A page has a title, a text and one thing to do or watch:
//   scene  a conversation that plays by itself (ConversationScene.vue)
//   real   the real screens of the chat with an invented client (RealScene.vue)
//   hunt   "toque onde…", on the same conversation
//   route  the stops of a move
//   reply  clients waiting for an answer, to choose from
//   sort   pode ou não pode, one card at a time
//   facts  short rules to keep
//   people who helps
//   quiz   questions that need the right answer to go on
//   exam   the final questions, with a grade
//   end    the day in order

const chat = (name, label, parts, steps, more = {}) => ({
  name,
  label,
  parts,
  steps,
  ...more,
});

const SCREEN = chat(
  'Marina Exemplo',
  'Orçamento feito',
  [
    { id: 'c1', type: 'them', text: 'Vocês desmontam guarda-roupa?' },
    {
      id: 'a1',
      type: 'us',
      text: 'Desmontamos sim, Marina! É só um guarda-roupa?',
    },
    { id: 'c2', type: 'them', text: 'Só um, de 6 portas' },
  ],
  []
);

const WELCOME = {
  key: 'welcome',
  name: 'Boas-vindas',
  icon: 'i-lucide-hand',
  pages: [
    {
      title: 'Que bom ter você na Rotta, {name}!',
      text: 'A Rotta Brasil Express leva mudanças de um estado para outro, no Brasil inteiro. Você vai cuidar de quem está mudando de vida, e este é o seu primeiro passo.',
      block: { type: 'hero' },
      note: 'Leva uns 20 minutos. Dá para parar quando quiser: o chat guarda onde você estava.',
    },
    {
      title: 'Quem ajuda você',
      text: 'Ninguém sabe tudo no primeiro dia. Na dúvida, pergunte antes de responder ao cliente.',
      block: {
        type: 'people',
        people: [
          {
            name: 'Caio',
            role: 'Gerente',
            text: 'Chame no dia a dia: dúvida sobre um cliente, um documento, uma data ou um pagamento.',
          },
          {
            name: 'Kelvin',
            role: 'Direção e sistema',
            text: 'Decide valores e descontos e cuida do chat. Chame se o seu acesso não abrir.',
          },
          {
            name: 'Isabela',
            role: 'A nossa IA',
            text: 'Atende junto com você, a qualquer hora. Você vai conhecer o trabalho dela daqui a pouco.',
          },
        ],
      },
    },
  ],
};

const JOURNEY = {
  key: 'journey',
  name: 'O caminho da mudança',
  icon: 'i-lucide-route',
  pages: [
    {
      title: 'Toda mudança passa por seis paradas',
      text: 'Toque em cada parada. Veja o que acontece ali e qual é a sua parte.',
      block: {
        type: 'route',
        stops: [
          {
            name: 'Chegou',
            title: 'O cliente chama no WhatsApp',
            text: 'A Isabela responde e pergunta de onde, para onde, quando e o que vai na mudança.',
            you: 'Acompanhe. Se aparecer o aviso “Precisa de uma pessoa”, a conversa é sua.',
          },
          {
            name: 'Orçamento',
            title: 'O valor é calculado',
            text: 'Com a lista completa, o pedido vai para o Kelvin, que confere e envia o orçamento na própria conversa.',
            you: 'Tire as dúvidas do cliente sobre o que está no orçamento. O valor nunca sai de você.',
          },
          {
            name: 'Contrato',
            title: 'O cliente quer fechar',
            text: 'Ele manda o documento e os endereços completos. O chat já prepara o contrato com esses dados.',
            you: 'Confira tudo, envie para assinar e acompanhe. Depois da assinatura vem o sinal de 20%, que reserva a data.',
          },
          {
            name: 'Coleta',
            title: 'O caminhão vai buscar',
            text: 'O inventário lista o que entra no caminhão. Nesse dia o cliente paga 40%.',
            you: 'Confirme a data e os ajudantes antes, e mantenha o cliente avisado.',
          },
          {
            name: 'Entrega',
            title: 'A mudança chega',
            text: 'Os últimos 40% são pagos no destino, antes de descarregar.',
            you: 'Avise a previsão de chegada e pergunte se deu tudo certo.',
          },
          {
            name: 'Finalizado',
            title: 'Tudo entregue e pago',
            text: 'O chat confere a entrega, o pagamento e as assinaturas, e pergunta se pode finalizar.',
            you: 'Confira a lista e clique em Finalizar. O cliente sai da fila.',
          },
        ],
      },
    },
    {
      title: 'Pergunta rápida',
      block: {
        type: 'quiz',
        questions: [
          {
            ask: 'O cliente disse “vamos fechar!”. A data dele já está reservada?',
            options: [
              [
                'Sim, ele confirmou.',
                'Querer fechar ainda não reserva a data.',
              ],
              [
                'Ainda não. Faltam o contrato assinado e o sinal.',
                true,
                'Isso mesmo. Sem contrato, nada está agendado.',
              ],
              [
                'Só se a mudança for na mesma semana.',
                'A regra vale para qualquer data.',
              ],
            ],
          },
          {
            ask: 'Como o cliente paga a mudança?',
            options: [
              [
                'Metade na coleta e metade na entrega.',
                'Muita gente pede assim, mas não é o nosso modelo.',
              ],
              ['Tudo na entrega.', 'Não trabalhamos desse jeito.'],
              [
                '20% de sinal, 40% na coleta e 40% na entrega.',
                true,
                'Certo. É uma regra fixa. No cartão, dá para parcelar em até 12 vezes.',
              ],
            ],
          },
        ],
      },
    },
  ],
};

const SCREENS = {
  key: 'screen',
  name: 'A sua tela',
  icon: 'i-lucide-monitor-smartphone',
  pages: [
    {
      title: 'Conheça a tela da conversa',
      text: 'Parece o WhatsApp, com algumas ajudas a mais. Assista uma vez e depois é com você.',
      block: {
        type: 'scene',
        ...SCREEN,
        steps: [
          { at: 'c1', say: 'O que o cliente escreve fica à esquerda.' },
          {
            at: 'a1',
            say: 'O que a Rotta responde fica à direita, seja você ou a Isabela.',
          },
          {
            at: 'label',
            say: 'A etiqueta mostra em que etapa o cliente está. Quase sempre ela muda sozinha.',
          },
          {
            at: 'profile',
            say: 'No Perfil estão as cidades, a data, a lista de itens, os serviços e os orçamentos.',
          },
          {
            at: 'ai',
            say: 'O robô mostra se a Isabela está respondendo este cliente.',
          },
          {
            at: 'contract',
            say: 'Fazer contrato abre o documento já preenchido com o que o chat sabe.',
          },
          {
            at: 'field',
            type: 'Sim! Desmontamos e montamos lá.',
            say: 'Aqui você escreve. O clipe anexa arquivos e o microfone grava áudio.',
          },
        ],
      },
    },
    {
      title: 'Agora é você: onde fica?',
      text: 'Toque no lugar certo da tela. Errar aqui não tem problema.',
      block: {
        type: 'hunt',
        ...SCREEN,
        asks: [
          {
            ask: 'O cliente pergunta qual data ele tinha passado. Onde você olha?',
            at: 'profile',
            hint: 'A data fica guardada junto com as cidades e a lista.',
            right: 'Isso! Quase tudo o que o cliente já disse está no Perfil.',
          },
          {
            ask: 'Você quer saber em que etapa esse cliente está.',
            at: 'label',
            hint: 'É a plaquinha colorida ao lado do nome.',
            right: 'Certo. A etiqueta conta a etapa de longe.',
          },
          {
            ask: 'Você quer que a Isabela volte a responder esse cliente.',
            at: 'ai',
            hint: 'Procure o robô.',
            right: 'Isso mesmo, é no botão do robô.',
          },
        ],
      },
    },
    {
      title: 'O menu do lado',
      text: 'É por ele que você anda pelo chat. No celular, ele abre no botão do canto.',
      block: {
        type: 'facts',
        facts: [
          [
            'i-lucide-messages-square',
            'Conversas',
            'Todos os clientes. Abaixo ficam as etapas, como Orçamentos e Clientes Fechados.',
          ],
          [
            'i-lucide-calendar-days',
            'Calendário',
            'As coletas e as entregas de cada dia.',
          ],
          [
            'i-lucide-gift',
            'Novidades',
            'O que mudou no chat, com um passo a passo na tela.',
          ],
          [
            'i-lucide-bug',
            'Relatar problema',
            'Algo não funcionou? Conte por ali, com foto ou vídeo.',
          ],
          [
            'i-lucide-smartphone',
            'Instalar o app',
            'Coloca o RottaChat na tela do seu celular, com avisos.',
          ],
        ],
      },
    },
  ],
};

const ASSISTANT = {
  key: 'assistant',
  name: 'A Isabela',
  icon: 'i-lucide-bot',
  pages: [
    {
      title: 'A Isabela começa a conversa por você',
      text: 'Ela é a IA da Rotta. Responde a qualquer hora e deixa tudo organizado antes de você chegar.',
      block: {
        type: 'scene',
        ...chat(
          'Otávio Exemplo',
          'Primeiro contato',
          [
            {
              id: 'c1',
              type: 'them',
              text: 'Oi, preciso mudar de Santos para Goiânia',
            },
            {
              id: 'a1',
              type: 'us',
              who: 'Isabela',
              text: 'Oi, Otávio! O que vai na mudança? Pode mandar áudio ou foto, se for mais fácil.',
              off: true,
            },
            { id: 'c2', type: 'audio', text: 'Áudio de 0:38', off: true },
            {
              id: 'n1',
              type: 'note',
              icon: 'i-lucide-clipboard-check',
              text: 'Perfil da mudança preenchido',
              sub: 'Santos para Goiânia, geladeira, sofá, cama e 15 caixas',
              off: true,
            },
          ],
          [
            { at: 'c1', say: 'O cliente chama, às vezes de madrugada.' },
            {
              at: 'a1',
              show: ['a1'],
              say: 'A Isabela responde na hora e pergunta o que falta.',
            },
            {
              at: 'c2',
              show: ['c2'],
              say: 'Ela entende texto, áudio, foto e documento.',
            },
            {
              at: 'n1',
              show: ['n1'],
              say: 'E preenche o Perfil. Leia antes de falar com o cliente, para não perguntar de novo.',
            },
          ]
        ),
      },
    },
    {
      title: 'Você ou ela: um de cada vez',
      text: 'Para o cliente, é sempre a Rotta falando. Por isso os dois não respondem juntos.',
      block: {
        type: 'scene',
        ...chat(
          'Otávio Exemplo',
          'Orçamento feito',
          [
            {
              id: 'c1',
              type: 'them',
              text: 'A rua é estreita, o caminhão entra?',
            },
            {
              id: 'u1',
              type: 'us',
              who: 'Você',
              text: 'Oi, Otávio! Vou confirmar com a equipe e já te respondo.',
              off: true,
            },
          ],
          [
            {
              at: 'ai',
              say: 'Robô ligado: a Isabela está respondendo este cliente.',
            },
            {
              at: 'field',
              type: 'Oi, Otávio! Vou confirmar com a equipe e já te respondo.',
              say: 'Você decide responder.',
            },
            {
              at: 'u1',
              show: ['u1'],
              ai: false,
              say: 'Assim que a sua mensagem sai, a Isabela para de responder este cliente. A conversa é sua.',
            },
            {
              at: 'ai',
              say: 'O robô fica desligado até alguém ligar de novo.',
            },
            {
              at: 'ai',
              tap: true,
              ai: true,
              say: 'Resolveu? Clique no robô e ela volta a cuidar da conversa.',
            },
          ]
        ),
      },
    },
    {
      title: 'Pergunta rápida',
      block: {
        type: 'quiz',
        questions: [
          {
            ask: 'Você respondeu uma dúvida, resolveu tudo e vai sair. O robô está desligado. O que fazer?',
            options: [
              [
                'Nada, ele liga sozinho.',
                'Ele continua desligado, e o cliente pode ficar sem resposta à noite.',
              ],
              [
                'Ligar o robô, para a Isabela seguir com o cliente.',
                true,
                'Isso. Assim ninguém fica sem resposta quando você não está.',
              ],
              [
                'Mandar “até amanhã” e deixar assim.',
                'O cliente pode escrever mais tarde e ninguém vai responder.',
              ],
            ],
          },
          {
            ask: 'O cliente mandou a lista de móveis em áudio. Você precisa pedir por escrito?',
            options: [
              [
                'Sim, áudio não serve para orçamento.',
                'A Isabela ouve o áudio e passa tudo para o Perfil.',
              ],
              [
                'Não. Primeiro olho o Perfil, que já deve estar preenchido.',
                true,
                'Certo. Se faltar alguma coisa, pergunte só o que falta.',
              ],
            ],
          },
        ],
      },
    },
  ],
};

const PERSON = {
  key: 'person',
  name: 'Precisa de você',
  icon: 'i-lucide-bell',
  pages: [
    {
      title: 'O aviso mais importante do dia',
      text: 'Quando a Isabela não pode resolver, a conversa ganha o aviso “Precisa de uma pessoa”. Comece sempre por elas.',
      block: {
        type: 'scene',
        ...chat(
          'Helena Exemplo',
          'Caio Atenção',
          [
            {
              id: 'c1',
              type: 'them',
              text: 'O prédio só aceita mudança até as 16h. Dá tempo?',
            },
            {
              id: 'n1',
              type: 'note',
              tone: 'amber',
              icon: 'i-lucide-bell',
              text: 'Helena precisa de uma pessoa',
              sub: 'Quer saber se a coleta termina até as 16h',
              off: true,
            },
            {
              id: 'u1',
              type: 'us',
              who: 'Você',
              text: 'Oi, Helena! Vou ver o horário com a equipe da coleta e te falo ainda hoje.',
              off: true,
            },
            {
              id: 'n2',
              type: 'note',
              tone: 'sage',
              icon: 'i-lucide-circle-check',
              text: 'Respondido',
              sub: 'O aviso saiu sozinho',
              off: true,
            },
          ],
          [
            {
              at: 'c1',
              say: 'A cliente pergunta algo que a Isabela não pode garantir.',
            },
            {
              at: 'n1',
              show: ['n1'],
              say: 'O aviso aparece na lista e dentro da conversa, com o motivo.',
            },
            {
              at: 'field',
              type: 'Oi, Helena! Vou ver o horário com a equipe da coleta e te falo ainda hoje.',
              say: 'Você responde e vai atrás da informação. Diga o que vai fazer e quando volta.',
            },
            {
              at: 'n2',
              show: ['u1', 'n2'],
              hide: ['n1'],
              say: 'Com a sua resposta, o aviso some na hora.',
            },
          ]
        ),
      },
    },
    {
      title: 'Veja o aviso de verdade',
      text: 'Este é o aviso que você vai encontrar no chat.',
      block: {
        type: 'real',
        steps: [
          {
            scene: 'person',
            focus: '.person-chip',
            say: 'Na lista de conversas, ele fica embaixo do nome do cliente.',
          },
          {
            scene: 'person',
            focus: '.person-bar',
            say: 'Dentro da conversa, fica acima do campo de mensagem.',
          },
          {
            scene: 'person',
            focus: '.person-bar__actions',
            say: 'Resolveu por telefone? Clique em Já resolvi.',
          },
          {
            scene: 'person-done',
            focus: '.is-ours',
            say: 'Respondeu por aqui? Não precisa clicar em nada.',
          },
        ],
      },
    },
    {
      title: 'Pergunta rápida',
      block: {
        type: 'quiz',
        questions: [
          {
            ask: 'Você abriu o chat de manhã e há 30 conversas. Por onde começa?',
            options: [
              [
                'Pela mais recente, no alto da lista.',
                'A mais recente pode já estar com a Isabela.',
              ],
              [
                'Pelas que têm o aviso “Precisa de uma pessoa”.',
                true,
                'Isso. São os clientes que só você pode ajudar agora.',
              ],
              [
                'Pelas que têm orçamento mais alto.',
                'Todo cliente que espera vem primeiro.',
              ],
            ],
          },
        ],
      },
    },
  ],
};

const LABELS = {
  key: 'labels',
  name: 'As etiquetas',
  icon: 'i-lucide-tags',
  pages: [
    {
      title: 'A etiqueta conta a história do cliente',
      text: 'O chat troca as etiquetas sozinho na maior parte do tempo. Você precisa saber ler.',
      block: {
        type: 'facts',
        facts: [
          [
            'i-lucide-message-circle',
            'Primeiro, segundo e terceiro contato',
            'Ainda sem orçamento. O chat chama de novo quem parou de responder.',
          ],
          [
            'i-lucide-calculator',
            'Kelvin',
            'O pedido está com o Kelvin, para calcular ou rever o valor.',
          ],
          [
            'i-lucide-receipt-text',
            'Orçamento feito',
            'O cliente já recebeu o valor e está decidindo.',
          ],
          [
            'i-lucide-headset',
            'Caio Atenção',
            'Quer fechar ou precisa de alguém da equipe. É prioridade.',
          ],
          [
            'i-lucide-handshake',
            'Clientes fechados',
            'Contrato feito. A mudança está em andamento.',
          ],
          [
            'i-lucide-calendar-clock',
            'Mudança futura',
            'Só vai mudar daqui a alguns meses. O chat lembra de chamar.',
          ],
          ['i-lucide-circle-check-big', 'Finalizados', 'Entregue e pago.'],
          [
            'i-lucide-archive',
            'Arquivados',
            'Desistiu, fechou com outra empresa ou não atendemos a rota.',
          ],
        ],
      },
    },
    {
      title: 'Em qual etiqueta ele está?',
      text: 'Leia o que o cliente disse e escolha.',
      block: {
        type: 'quiz',
        questions: [
          {
            ask: '“Gostei do valor! Como faço para fechar?”',
            options: [
              ['Mudança futura', 'Ele quer resolver agora.'],
              [
                'Caio Atenção',
                true,
                'Isso. Cliente querendo fechar é a maior prioridade.',
              ],
              ['Finalizados', 'Esse é só para mudança entregue e paga.'],
            ],
          },
          {
            ask: '“Só vou mudar em julho, quando acabar o contrato do aluguel.”',
            options: [
              ['Arquivados', 'Ele não desistiu, só não chegou a hora dele.'],
              [
                'Mudança futura',
                true,
                'Certo. O chat chama de novo perto da data.',
              ],
              ['Clientes fechados', 'Ainda não existe contrato.'],
            ],
          },
          {
            ask: '“Obrigada, mas já contratei outra transportadora.”',
            options: [
              [
                'Arquivados',
                true,
                'Isso. Agradeça com educação: ele pode voltar um dia.',
              ],
              ['Orçamento feito', 'Ele já decidiu, não está mais avaliando.'],
              ['Caio Atenção', 'O Caio só entra quando há algo para resolver.'],
            ],
          },
        ],
      },
    },
  ],
};

const TALK = {
  key: 'talk',
  name: 'Conversar bem',
  icon: 'i-lucide-message-circle-heart',
  pages: [
    {
      title: 'Como a Rotta fala',
      text: 'Escreva como você falaria com alguém conhecido: simples, com calma e com educação.',
      block: {
        type: 'facts',
        facts: [
          [
            'i-lucide-user-round',
            'Chame pelo nome',
            'O nome do cliente está no alto da conversa.',
          ],
          [
            'i-lucide-ear',
            'Responda o que ele perguntou',
            'Leia a mensagem inteira. Se ele fez duas perguntas, responda as duas.',
          ],
          [
            'i-lucide-clock-3',
            'Diga quando volta',
            '“Te respondo hoje à tarde” acalma. “Só um momento” deixa a pessoa no escuro.',
          ],
          [
            'i-lucide-search-check',
            'Leia antes de perguntar',
            'Pedir de novo o que ele já mandou passa a impressão de descuido.',
          ],
          [
            'i-lucide-heart-handshake',
            'Errou? Assuma e resolva',
            'Peça desculpa em uma frase e diga o que vai fazer agora.',
          ],
        ],
      },
    },
    {
      title: 'Pediu desconto? Não decida na hora',
      text: 'Quem decide o valor é o Kelvin. O pedido chega a ele sozinho.',
      block: {
        type: 'scene',
        ...chat(
          'Celso Exemplo',
          'Orçamento feito',
          [
            {
              id: 'u0',
              type: 'us',
              text: 'Orçamento final: R$ 4.600,00',
            },
            {
              id: 'c1',
              type: 'them',
              text: 'Se fizer por 4.000 eu fecho hoje',
              off: true,
            },
            {
              id: 'u1',
              type: 'us',
              who: 'Você',
              text: 'Entendi, Celso. Vou levar o seu pedido para quem cuida dos valores e te respondo por aqui.',
              off: true,
            },
            {
              id: 'u2',
              type: 'us',
              who: 'Setor Financeiro',
              text: 'A resposta do seu pedido',
              off: true,
            },
          ],
          [
            {
              at: 'c1',
              show: ['c1'],
              say: 'O cliente diz quanto quer pagar.',
            },
            {
              at: 'u1',
              show: ['u1'],
              say: 'Você mostra que ouviu, sem prometer nada.',
            },
            {
              at: 'label',
              label: 'Kelvin',
              say: 'A etiqueta muda para Kelvin: o pedido está com ele.',
            },
            {
              at: 'u2',
              show: ['u2'],
              label: 'Orçamento feito',
              say: 'A resposta chega na própria conversa, assinada pelo Setor Financeiro. Você continua daí.',
            },
          ]
        ),
      },
    },
    {
      title: 'Agora é você quem responde',
      text: 'Cinco clientes estão esperando. Escolha a resposta que você mandaria.',
      block: {
        type: 'reply',
        cases: [
          {
            name: 'Luana',
            about: 'Vai de Santos para Goiânia',
            says: 'Minha cachorrinha pode ir no caminhão?',
            options: [
              [
                'Pode sim, é só avisar o motorista.',
                'Nenhum animal vai no caminhão, nem com aviso.',
              ],
              [
                'Animais não conseguimos levar, Luana. O baú é fechado e muito quente, seria perigoso para ela. A sua mudança segue normal.',
                true,
                'Isso. Um não claro, com o motivo e com carinho.',
              ],
              [
                'Vou ver se dá e te aviso.',
                'A regra é fixa. Deixar em aberto só cria expectativa.',
              ],
            ],
          },
          {
            name: 'Paulo',
            about: 'Recebeu o orçamento de R$ 4.600,00',
            says: 'Outra empresa fez por R$ 3.900,00. Cobre?',
            options: [
              [
                'Cobrimos sim!',
                'Você não decide valor. Um sim aqui vira uma promessa.',
              ],
              [
                'Cuidado, essa empresa deve ser golpe.',
                'Nunca falamos mal de outra empresa.',
              ],
              [
                'Obrigado por contar, Paulo. O que está incluído no valor deles? Vou levar o seu pedido para quem cuida dos valores.',
                true,
                'Isso. Você entende a comparação e encaminha sem prometer.',
              ],
            ],
          },
          {
            name: 'Rita',
            about: 'Ainda não assinou o contrato',
            says: 'Então está marcado para o dia 12?',
            options: [
              [
                'Está marcado, pode ficar tranquila!',
                'Sem contrato, nada está marcado.',
              ],
              [
                'O dia 12 está anotado, Rita. Para reservar, faltam o contrato assinado e o sinal. Posso te mandar o contrato agora?',
                true,
                'Isso. Anotado é uma coisa, reservado é outra, e ela já sabe o próximo passo.',
              ],
              [
                'Acho que sim.',
                '“Acho” deixa a cliente insegura. Diga o que falta.',
              ],
            ],
          },
          {
            name: 'Diego',
            about: 'Mandou a CNH ontem',
            says: 'Já mandei meu documento e ninguém fez o contrato',
            options: [
              [
                'Pode mandar de novo, por favor?',
                'O documento já está na conversa. Procure antes de pedir outra vez.',
              ],
              ['Aguarde um momento.', 'Ele já esperou um dia inteiro.'],
              [
                'Desculpa a demora, Diego. Achei a sua CNH aqui e vou fazer o contrato agora.',
                true,
                'Isso. Reconhece a espera e resolve.',
              ],
            ],
          },
          {
            name: 'Sônia',
            about: 'Mudança com muitos vidros',
            says: 'Vocês embalam minhas louças?',
            options: [
              [
                'A embalagem fica por sua conta, Sônia. Se ajudar, te explico como proteger os vidros.',
                true,
                'Isso. A Rotta não embala nem envia material, mas pode orientar.',
              ],
              [
                'Embalamos tudo, sem custo.',
                'A Rotta não oferece embalagem. Isso viraria reclamação no dia.',
              ],
              [
                'Não sei, pergunte no dia da coleta.',
                'No dia já é tarde: ela precisa se preparar antes.',
              ],
            ],
          },
        ],
      },
    },
  ],
};

const DOCUMENTS = {
  key: 'documents',
  name: 'Os documentos',
  icon: 'i-lucide-file-signature',
  only: ['contract', 'service_order', 'inventory'],
  pages: [
    {
      title: 'Três documentos, todos dentro do chat',
      text: 'O cliente e o motorista assinam pelo celular. Nada é impresso.',
      block: {
        type: 'facts',
        facts: [
          [
            'i-lucide-file-signature',
            'Contrato',
            'É o que fecha a mudança. Traz o valor, as datas e os endereços. O cliente assina.',
          ],
          [
            'i-lucide-clipboard-list',
            'Ordem de serviço',
            'Explica o trabalho do frete para quem vai executar.',
          ],
          [
            'i-lucide-package-check',
            'Inventário',
            'A lista do que entra no caminhão, com os dados do motorista. O cliente e o motorista assinam.',
          ],
        ],
      },
    },
    {
      title: 'Como fazer um contrato',
      text: 'Estas são as telas de verdade, com uma cliente inventada.',
      block: {
        type: 'real',
        steps: [
          {
            scene: 'paper',
            say: 'A cliente manda o documento e o botão Fazer contrato aparece na conversa.',
          },
          {
            scene: 'doc-check',
            focus: '.doc-steps',
            say: 'O contrato tem quatro etapas. O alto da janela mostra em qual você está.',
          },
          {
            scene: 'doc-check',
            focus: '.doc-check__card',
            say: 'Conferir: tudo já vem preenchido. Leia nome, documento, endereços, datas e valor, um por um.',
          },
          {
            scene: 'doc-who',
            focus: '.person',
            say: 'Ver o PDF: confira se o documento é mesmo de quem vai assinar.',
          },
          {
            scene: 'doc-send',
            focus: '.doc-send__people',
            say: 'Enviar: a cliente recebe o link no WhatsApp dela, neste número.',
          },
          {
            scene: 'doc-track',
            focus: '.doc-track',
            say: 'Acompanhar: aqui você vê se ela já abriu e se já assinou.',
          },
          {
            scene: 'signing',
            focus: '.fin-btn.is-good',
            say: 'Não sabe assinar? Este botão põe a explicação e um vídeo na conversa. Você confere e envia.',
          },
        ],
      },
    },
    {
      title: 'Pergunta rápida',
      block: {
        type: 'quiz',
        questions: [
          {
            ask: 'O contrato abriu com tudo preenchido. Qual é o seu papel?',
            options: [
              [
                'Enviar logo, o sistema já conferiu.',
                'O sistema ajuda, mas um número trocado vira problema no dia.',
              ],
              [
                'Ler cada dado e comparar com a conversa antes de enviar.',
                true,
                'Isso. Valor, data, endereço completo e telefone são os que mais importam.',
              ],
              [
                'Digitar tudo de novo para garantir.',
                'Não precisa. Corrija só o que estiver errado.',
              ],
            ],
          },
          {
            ask: 'A cliente disse que assinou, mas o chat ainda mostra “aguardando”.',
            options: [
              [
                'Peço desculpa e digo que está tudo certo.',
                'Confirme primeiro: a assinatura pode ter parado no meio.',
              ],
              [
                'Abro o contrato, vejo em que ponto parou e ajudo a terminar.',
                true,
                'Isso. Muitas vezes falta só o último toque na tela dela.',
              ],
              [
                'Cancelo e mando outro contrato.',
                'Só refaça quando houver um erro no documento.',
              ],
            ],
          },
        ],
      },
    },
  ],
};

const CALENDAR = {
  key: 'calendar',
  name: 'Datas e calendário',
  icon: 'i-lucide-calendar-days',
  only: ['calendar'],
  pages: [
    {
      title: 'As datas têm uma folga combinada',
      text: 'Estrada tem chuva, bloqueio e trânsito. Por isso falamos de janela, e não de hora marcada.',
      block: {
        type: 'facts',
        facts: [
          [
            'i-lucide-calendar-range',
            'Janela de coleta',
            'Em geral, de 2 dias antes a 2 dias depois da data prevista. Em rota longa, pode ser de 3 dias.',
          ],
          [
            'i-lucide-sun',
            'Manhã ou tarde',
            'Hora exata não prometemos. Combinamos o período.',
          ],
          [
            'i-lucide-truck',
            'Entrega em dias úteis',
            'Entre Sul e Sudeste, de 2 a 3 dias úteis. Para o Centro-Oeste, de 3 a 4. Para o Norte e o Nordeste, de 5 a 7.',
          ],
          [
            'i-lucide-building-2',
            'Prédio e condomínio',
            'O cliente reserva o elevador e confere os horários permitidos antes do dia.',
          ],
        ],
      },
    },
    {
      title: 'O chat lembra você',
      text: 'Estes avisos aparecem no canto da tela. São as telas de verdade.',
      block: {
        type: 'real',
        corner: true,
        steps: [
          {
            scene: 'crew',
            focus: '.cal-crew',
            say: 'Dias antes da mudança, o chat pergunta se os ajudantes já foram contratados.',
          },
          {
            scene: 'crew',
            focus: '[data-act="all"]',
            say: 'Já estão certos? Um clique responde tudo daquele cliente.',
          },
          {
            scene: 'waiting',
            say: 'Aqui ele avisa quem ainda não assinou e oferece o lembrete.',
          },
          {
            scene: 'finish',
            focus: '.cal-checks',
            say: 'E, quando a mudança termina, mostra o que encontrou e pergunta se pode finalizar.',
          },
        ],
      },
    },
    {
      title: 'Pergunta rápida',
      block: {
        type: 'quiz',
        questions: [
          {
            ask: '“O caminhão chega às 14h em ponto?”',
            options: [
              [
                'Sim, às 14h.',
                'Se atrasar 20 minutos, a promessa foi quebrada.',
              ],
              [
                'Hora exata não consigo garantir, mas combinamos o período: manhã ou tarde.',
                true,
                'Isso. Honesto e com uma opção.',
              ],
              [
                'Chega quando der.',
                'O cliente precisa se organizar. Ofereça o período.',
              ],
            ],
          },
        ],
      },
    },
  ],
};

const RULES = {
  key: 'rules',
  name: 'O que fazemos ou não',
  icon: 'i-lucide-scale',
  pages: [
    {
      title: 'Pode ou não pode?',
      text: 'Estas são as dúvidas que mais aparecem. Responda uma por uma.',
      block: {
        type: 'sort',
        yes: 'Pode',
        no: 'Não pode',
        cards: [
          ['Levar uma moto', true, 'Pode, com o documento da moto em mãos.'],
          ['Levar um carro', false, 'Carro não, nem com taxa extra.'],
          [
            'Levar o gato da família',
            false,
            'Nenhum animal. O baú é fechado e quente.',
          ],
          [
            'Mudança de um bairro para outro, na mesma cidade',
            false,
            'Atendemos mudanças entre cidades distantes. Na mesma cidade, não.',
          ],
          [
            'Contratar ajudantes para carregar e descarregar',
            true,
            'Pode, com custo à parte. O motorista dirige e organiza a carga, mas não carrega.',
          ],
          [
            'Mandar caixas e plástico bolha para o cliente',
            false,
            'A Rotta não embala nem envia material.',
          ],
          [
            'Desmontar e montar móveis, se o cliente pedir',
            true,
            'Pode, com custo à parte. Anote quais móveis, um por um.',
          ],
          [
            'Subir o sofá pela varanda com corda',
            false,
            'Não fazemos içamento. O cliente contrata uma empresa própria para isso.',
          ],
          [
            'Guardar a mudança por um mês',
            false,
            'Não temos guarda-móveis. Coletamos, viajamos e entregamos.',
          ],
          [
            'Coletar no sábado',
            true,
            'Pode, se houver vaga e o condomínio permitir.',
          ],
          [
            'Levar botijão cheio ou gasolina',
            false,
            'Nada que pegue fogo ou seja perigoso.',
          ],
          ['Ir junto no caminhão', false, 'O cliente viaja por conta própria.'],
        ],
      },
    },
    {
      title: 'Três assuntos que pedem cuidado',
      text: 'Se o cliente insistir, chame o Caio.',
      block: {
        type: 'facts',
        facts: [
          [
            'i-lucide-shield',
            'Seguro',
            'É opcional, da Porto Seguro, e cotado à parte. Cobre roubo e furto. Não cobre risco, amassado nem quebra.',
          ],
          [
            'i-lucide-wrench',
            'Móvel que vai montado ou sem embalar',
            'Aceitamos, mas o risco de estragar fica por conta do cliente. Diga isso antes.',
          ],
          [
            'i-lucide-badge-alert',
            'Reclame Aqui',
            'A Rotta não tem página lá. Existe outra empresa de nome parecido. Peça para conferir o nome Rotta Brasil Express e o CNPJ 65.645.298/0001-32.',
          ],
        ],
      },
    },
  ],
};

const SAFETY = {
  key: 'safety',
  name: 'Segurança e ajuda',
  icon: 'i-lucide-shield-check',
  pages: [
    {
      title: 'Cuidar do cliente é cuidar dos dados dele',
      text: 'Você vai ver documentos, endereços e valores de muita gente.',
      block: {
        type: 'facts',
        facts: [
          [
            'i-lucide-lock-keyhole',
            'Conversa de cliente fica no RottaChat',
            'Não use o seu WhatsApp e não mande documentos para fora.',
          ],
          [
            'i-lucide-key-round',
            'A sua senha é só sua',
            'Ninguém da equipe vai pedir. Em computador emprestado, saia da conta.',
          ],
          [
            'i-lucide-landmark',
            'Dinheiro só na conta da Rotta',
            'Nunca passe a sua chave Pix nem a de outra pessoa.',
          ],
          [
            'i-lucide-history',
            'O que você faz fica registrado',
            'As mensagens podem ser lidas por quem lidera e por uma IA, para ajudar e para reconhecer o bom trabalho.',
          ],
        ],
      },
    },
    {
      title: 'Algo não funcionou?',
      text: 'Não fique tentando sem ajuda. Conte o que aconteceu.',
      block: {
        type: 'facts',
        facts: [
          [
            'i-lucide-bug',
            'Relatar problema',
            'Fica no fim do menu. Escreva o que você fez e anexe foto ou vídeo da tela. A resposta chega por lá.',
          ],
          [
            'i-lucide-rotate-cw',
            'Tela estranha ou parada',
            'Atualize a página. As suas conversas estão guardadas.',
          ],
          [
            'i-lucide-megaphone',
            'Comunicados',
            'São recados da direção. Leia e confirme quando aparecer.',
          ],
        ],
      },
    },
    {
      title: 'Pergunta rápida',
      block: {
        type: 'quiz',
        questions: [
          {
            ask: 'O cliente pede para continuar pelo seu WhatsApp pessoal, “que é mais rápido”.',
            options: [
              [
                'Passo o meu número, para agradar.',
                'A conversa sai do controle da empresa e o cliente fica sem proteção.',
              ],
              [
                'Explico que o atendimento é por aqui, para ficar tudo guardado e seguro.',
                true,
                'Isso. É uma proteção para ele e para você.',
              ],
            ],
          },
        ],
      },
    },
  ],
};

// The final questions. Each one is a moment of the day.
export const EXAM = [
  {
    ask: 'Um cliente novo diz: “quero mudar da Vila Mariana para a Mooca”, na mesma cidade.',
    options: [
      [
        'Explicar que atendemos mudanças entre cidades distantes e agradecer o contato.',
        true,
        'Certo. Melhor um não claro do que criar expectativa.',
      ],
      ['Pedir a lista de móveis.', 'Seria fazer o cliente perder tempo.'],
      [
        'Passar um valor aproximado.',
        'Não atendemos a rota, e valor nunca sai de você.',
      ],
    ],
  },
  {
    ask: 'O cliente quer saber o valor e o orçamento ainda está com o Kelvin.',
    options: [
      [
        'Dizer um valor parecido com o de outro cliente.',
        'Cada mudança tem o seu valor, e quem passa é o Kelvin.',
      ],
      [
        'Dizer que está sendo calculado e que chega por aqui.',
        true,
        'Certo. Sem chute e sem sumiço.',
      ],
      [
        'Não responder até ficar pronto.',
        'O silêncio faz o cliente ir embora.',
      ],
    ],
  },
  {
    ask: 'Depois do orçamento, o cliente escreve: “vou levar também uma geladeira”.',
    options: [
      [
        'Dizer que uma geladeira não muda nada.',
        'Qualquer item a mais precisa ser conferido.',
      ],
      [
        'Anotar e avisar que o orçamento será atualizado antes de seguir.',
        true,
        'Certo. Só quem calcula diz se o valor muda.',
      ],
      ['Somar R$ 200 por conta própria.', 'Você não calcula nem altera valor.'],
    ],
  },
  {
    ask: 'A conversa tem o aviso “Precisa de uma pessoa”. Você ainda não sabe a resposta.',
    options: [
      [
        'Responder agora, dizer o que vai verificar e quando volta.',
        true,
        'Certo. O cliente sabe que há alguém cuidando.',
      ],
      [
        'Clicar em Já resolvi e seguir.',
        'O aviso some e o cliente fica sem resposta.',
      ],
      ['Esperar ter a resposta completa.', 'Ele não sabe que você está vendo.'],
    ],
  },
  {
    ask: '“Paguei o sinal, olha o comprovante.” O que vem primeiro?',
    options: [
      [
        'Dizer que a data está reservada.',
        'Primeiro confirme que o dinheiro é para a Rotta e que o contrato está assinado.',
      ],
      [
        'Agradecer e conferir o comprovante e o contrato com a equipe.',
        true,
        'Certo. Na dúvida, chame o Caio.',
      ],
      ['Pedir outro comprovante.', 'Ele já mandou. Confira o que chegou.'],
    ],
  },
  {
    ask: 'O cliente está bravo porque o caminhão atrasou.',
    options: [
      [
        'Explicar que atraso é normal.',
        'Para ele não é. Isso aumenta a irritação.',
      ],
      [
        'Pedir desculpa, dizer o que você vai verificar agora e chamar o Caio.',
        true,
        'Certo. Acolha, aja e não enfrente sem ajuda.',
      ],
      ['Deixar a Isabela responder.', 'Reclamação precisa de gente.'],
    ],
  },
  {
    ask: 'Quem carrega os móveis da casa até o caminhão?',
    options: [
      ['O motorista, está incluído.', 'O motorista dirige e organiza a carga.'],
      [
        'Os ajudantes contratados ou pessoas do próprio cliente.',
        true,
        'Certo. Combine isso antes, para não faltar gente no dia.',
      ],
      ['A Isabela organiza.', 'Ela é a IA do chat.'],
    ],
  },
  {
    ask: '“O seguro cobre se riscar a minha mesa?”',
    options: [
      [
        'Não. Ele é para roubo e furto. Risco e quebra não entram.',
        true,
        'Certo. Por isso recomendamos embalar e desmontar bem.',
      ],
      ['Sim, cobre tudo.', 'Essa promessa vira prejuízo para o cliente.'],
      ['O seguro já está incluído.', 'É opcional e cotado à parte.'],
    ],
  },
  {
    ask: 'Você vai fazer o contrato e o telefone do cliente está diferente do da conversa.',
    options: [
      ['Enviar assim mesmo.', 'O link pode chegar a outra pessoa.'],
      [
        'Parar e confirmar o número antes de enviar.',
        true,
        'Certo. Contrato no número errado expõe os dados dele.',
      ],
      ['Apagar o telefone.', 'Sem o número, ele não recebe para assinar.'],
    ],
  },
  {
    ask: 'Você terminou de ajudar um cliente às 18h e vai embora.',
    options: [
      [
        'Ligar o robô da conversa.',
        true,
        'Certo. A Isabela continua enquanto você descansa.',
      ],
      ['Arquivar a conversa.', 'Arquivados é para quem desistiu.'],
      ['Deixar como está.', 'Com o robô desligado, ninguém responde à noite.'],
    ],
  },
  {
    ask: 'O cliente quer pagar 50% agora e 50% na entrega.',
    options: [
      ['Aceitar, é quase a mesma coisa.', 'O modelo é fixo.'],
      [
        'Explicar o modelo 20%, 40% e 40% e lembrar do cartão em até 12 vezes.',
        true,
        'Certo. Diz a regra e oferece uma saída.',
      ],
      ['Dizer que não e encerrar.', 'Faltou mostrar o que ele pode fazer.'],
    ],
  },
  {
    ask: 'A tela travou no meio de um atendimento e você não sabe por quê.',
    options: [
      [
        'Atualizar a página e, se continuar, usar Relatar problema com uma foto.',
        true,
        'Certo. Com a foto fica muito mais fácil arrumar.',
      ],
      [
        'Continuar pelo seu WhatsApp.',
        'A conversa do cliente não pode sair do RottaChat.',
      ],
      ['Esperar que alguém perceba.', 'Ninguém vê a sua tela. Conte.'],
    ],
  },
];

const FINAL = {
  key: 'exam',
  name: 'Prova final',
  icon: 'i-lucide-graduation-cap',
  pages: [
    {
      title: 'Hora de juntar tudo',
      text: 'São {questions} momentos do dia a dia. A nota vale a primeira resposta, e o que você errar volta no fim para aprender.',
      block: { type: 'exam' },
    },
    {
      title: 'Tudo pronto para começar, {name}',
      text: 'O resto vem com a prática, e com perguntas.',
      block: {
        type: 'end',
        day: [
          [
            'i-lucide-bell',
            'Comece por quem tem aviso',
            'São os clientes que precisam de você agora.',
          ],
          [
            'i-lucide-book-open',
            'Leia o Perfil antes de responder',
            'Quase sempre a informação já está lá.',
          ],
          [
            'i-lucide-bot',
            'Resolveu? Ligue o robô',
            'A Isabela segue com o cliente.',
          ],
          [
            'i-lucide-moon',
            'Termine o dia sem ninguém esperando',
            'Faltou uma resposta? Avise o cliente e peça ajuda ao Caio.',
          ],
        ],
      },
    },
  ],
};

export const CHAPTERS = [
  WELCOME,
  JOURNEY,
  SCREENS,
  ASSISTANT,
  PERSON,
  LABELS,
  TALK,
  DOCUMENTS,
  CALENDAR,
  RULES,
  SAFETY,
  FINAL,
];

// Only what this person will use. `can` is null for who leads, who sees it all.
export const chaptersFor = can =>
  CHAPTERS.filter(({ only }) => !can || !only || only.some(key => can[key]));
