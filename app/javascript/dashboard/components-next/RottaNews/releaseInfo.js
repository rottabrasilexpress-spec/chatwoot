// How each update appears in "Novidades": one line each, in the words of who
// uses the chat. The steps come from release.js, under the same id.
export const KINDS = {
  new: { name: 'Novo', plural: 'Novos', icon: 'i-lucide-sparkles' },
  better: {
    name: 'Melhorou',
    plural: 'Melhorias',
    icon: 'i-lucide-trending-up',
  },
  fix: { name: 'Conserto', plural: 'Consertos', icon: 'i-lucide-wrench' },
};

export const RELEASE_INFO = {
  '2026-12-23-calendario': {
    kind: 'new',
    icon: 'i-lucide-calendar-days',
    title: 'Calendário de coletas e entregas',
    text: 'Todas as viagens por mês, com os feriados e a equipe que falta contratar.',
  },
  '2026-12-24-ajustes': {
    kind: 'fix',
    icon: 'i-lucide-calendar-check',
    title: 'Calendário e Financeiro mais certos',
    text: 'O X aparece só em frete entregue, e o comprovante conta uma vez só.',
  },
  '2026-12-24-relatos': {
    kind: 'new',
    icon: 'i-lucide-bug',
    title: 'Relatar problema',
    text: 'Avise com foto ou vídeo e acompanhe a resposta no mesmo lugar.',
  },
  '2026-12-24-vencimento': {
    kind: 'better',
    icon: 'i-lucide-wallet',
    title: 'Financeiro com a data certa',
    text: 'O vencimento das parcelas acompanha a data do Calendário.',
  },
  '2026-12-24-voz-da-isabela': {
    kind: 'better',
    icon: 'i-lucide-messages-square',
    title: 'Isabela com menos frase pronta',
    text: 'Uma mensagem nova depois do orçamento e respostas mais naturais.',
  },
  '2026-12-24b-alerta': {
    kind: 'better',
    icon: 'i-lucide-shield-check',
    title: 'O alerta de contradição erra menos',
    text: 'Vale o que o cliente disse por último, e nota interna não conta.',
  },
  '2026-12-24e-avisos': {
    kind: 'new',
    icon: 'i-lucide-signature',
    title: 'Finalizar a mudança e cobrar assinatura',
    text: 'Dois avisos no canto da tela, cada um resolvido com um clique.',
  },
  '2026-12-24f-orcamentos': {
    kind: 'new',
    icon: 'i-lucide-history',
    title: 'Todos os orçamentos no perfil',
    text: 'O que foi enviado, quando, e o que mudou de um para o outro.',
  },
  '2026-12-24g-mudanca-futura': {
    kind: 'new',
    icon: 'i-lucide-calendar-clock',
    title: 'Mudança futura',
    text: 'Quem só vai mudar daqui a meses é chamado na hora certa.',
  },
  '2026-12-24h-novidades': {
    kind: 'new',
    icon: 'i-lucide-gift',
    title: 'Valor contratado, PDF e Novidades',
    text: 'O valor que vale em destaque e o PDF de cada orçamento.',
  },
  '2026-12-24i-atencao': {
    kind: 'fix',
    icon: 'i-lucide-tag',
    title: 'Caio Atenção e PDF mais certos',
    text: 'A etiqueta fica quando o cliente pede uma pessoa ou reclama.',
  },
  '2026-12-24j-ajustes': {
    kind: 'fix',
    icon: 'i-lucide-refresh-cw',
    title: 'PDF do mesmo dia e atualização da página',
    text: 'Cada PDF entra com o seu valor, e a página espera o chat voltar.',
  },
  '2026-12-25a-avisos': {
    kind: 'fix',
    icon: 'i-lucide-bell-ring',
    title: 'Menos cliente sem resposta',
    text: 'Cliente fechado que pergunta, muda a data ou o endereço avisa o Caio.',
  },
  '2026-12-25b-grupo': {
    kind: 'fix',
    icon: 'i-ph-whatsapp-logo',
    title: 'Grupo do motorista e Desfazer',
    text: 'A extensão funciona em todos os computadores, e desfazer um Finalizar volta a entrega também.',
  },
  '2026-12-25c-arquivados': {
    kind: 'new',
    icon: 'i-lucide-archive-restore',
    title: 'A Isabela atende dentro de Arquivados',
    text: 'O cliente só sai de Arquivados quando volta a tratar da mudança dele.',
  },
  '2026-12-25d-motorista': {
    kind: 'new',
    icon: 'i-lucide-truck',
    title: 'Resumo do frete para o motorista',
    text: 'O texto fica pronto no perfil do cliente. E a cubagem ganhou o botão Recalcular.',
  },
  '2026-12-26a-preco': {
    kind: 'better',
    icon: 'i-lucide-triangle-alert',
    title: 'Alerta de preço baixo',
    text: 'Aparece no perfil quando a cubagem recalculada muda a faixa de preço.',
  },
  '2026-12-26b-tutorial': {
    kind: 'better',
    icon: 'i-lucide-presentation',
    title: 'Novidades mostradas na tela',
    text: 'O tutorial abre o lugar da mudança, circula, aponta e mostra o clique.',
  },
  '2026-12-26c-motorista': {
    kind: 'better',
    icon: 'i-lucide-truck',
    title: 'Janela do frete para o motorista',
    text: 'Botão próprio no perfil, valor com e sem ajudantes e texto em um clique.',
  },
  '2026-12-26d-fechamento': {
    kind: 'better',
    icon: 'i-lucide-handshake',
    title: 'WhatsApp avisa quem quer fechar',
    text: 'O Caio recebe no celular dele só os clientes que querem fechar.',
  },
  '2026-12-26e-equipe': {
    kind: 'better',
    icon: 'i-lucide-users',
    title: 'Aviso de ajudantes mais calmo',
    text: 'Uma pergunta por cliente, e o lembrete só volta na manhã seguinte.',
  },
  '2026-12-26f-pessoa': {
    kind: 'new',
    icon: 'i-lucide-bell',
    title: 'Precisa de uma pessoa',
    text: 'O chat mostra quem está em Caio Atenção e ainda não teve resposta.',
  },
  '2026-12-26g-rapidez': {
    kind: 'better',
    icon: 'i-lucide-gauge',
    title: 'Chat mais rápido',
    text: 'Abre mais depressa, troca de tela com menos espera e guarda o que você digitava.',
  },
  '2026-12-26h-cores': {
    kind: 'new',
    icon: 'i-lucide-palette',
    title: 'Qualquer cor e menos recusas esquecidas',
    text: 'Dezenas de tons por parte do chat, aviso em uma linha e arquivamento mais esperto.',
  },
  '2026-12-26i-recusas': {
    kind: 'fix',
    icon: 'i-lucide-archive',
    title: 'Nenhuma recusa fica para trás',
    text: 'Se a IA estiver fora do ar quando o cliente recusar, o chat tenta de novo sozinho.',
  },
  '2026-12-27a-app': {
    kind: 'new',
    icon: 'i-lucide-smartphone',
    title: 'O chat virou aplicativo',
    text: 'Instale no Android ou no iPhone, com ícone próprio, tela cheia e avisos de mensagem.',
  },
  '2026-12-27b-video': {
    kind: 'new',
    icon: 'i-lucide-clapperboard',
    title: 'Vídeo que ensina a assinar o contrato',
    text: 'Um clique põe a mensagem e o vídeo no campo, logo depois de enviar o contrato.',
  },
  '2026-12-27c-saida': {
    kind: 'fix',
    icon: 'i-lucide-bell-off',
    title: 'Saiu da conta, os avisos param',
    text: 'O celular de quem sai da conta deixa de mostrar mensagens de clientes. Quem volta recebe de novo.',
  },
  '2026-12-27d-grupo': {
    kind: 'fix',
    icon: 'i-lucide-users-round',
    title: 'Grupo do motorista mais certo',
    text: 'O WhatsApp do motorista já vem junto e o grupo sai no nome de quem está no chat.',
  },
  '2026-12-27e-menu': {
    kind: 'better',
    icon: 'i-lucide-messages-square',
    title: 'Conversas abre todas de uma vez',
    text: 'O item repetido saiu do menu. As etapas continuam embaixo, e a setinha esconde a lista.',
  },
  '2026-12-27f-documentos': {
    kind: 'new',
    icon: 'i-lucide-file-signature',
    title: 'Documentos feitos no chat',
    text: 'Contrato, inventário e ordem de serviço: confira, veja o PDF, envie para assinar e acompanhe sem abrir o hub.',
  },
  '2026-12-27g-resolvi': {
    kind: 'fix',
    icon: 'i-lucide-check',
    title: 'Já resolvi com um clique',
    text: 'O aviso de quem precisa de uma pessoa some na hora, e dá para desfazer.',
  },
  '2026-12-27h-total': {
    kind: 'new',
    icon: 'i-lucide-pencil',
    title: 'Alterar o valor total',
    text: 'No Financeiro, a diferença vai só para as parcelas que ainda faltam.',
  },
  '2026-12-27i-documentos': {
    kind: 'better',
    icon: 'i-lucide-shield-check',
    title: 'Documentos mais seguros',
    text: 'Escolha o documento do cliente no computador e veja mais avisos antes de enviar.',
  },
  '2026-12-27j-valor': {
    kind: 'better',
    icon: 'i-lucide-wallet',
    title: 'Mudar o valor pelo perfil',
    text: 'Escreva o novo valor no perfil e ele vale também no Financeiro e no hub.',
  },
  '2026-12-27k-confirmar': {
    kind: 'better',
    icon: 'i-lucide-shield-check',
    title: 'Confirmação para valor muito diferente',
    text: 'O chat pergunta de novo quando o novo total parece ter um zero a mais ou a menos.',
  },
  '2026-12-27l-fechando': {
    kind: 'fix',
    icon: 'i-lucide-bell-ring',
    title: 'Dados do contrato chamam o Caio',
    text: 'Quem manda o endereço ou o documento que pedimos para o contrato entra em Caio Atenção.',
  },
  '2026-12-27m-transporte': {
    kind: 'new',
    icon: 'i-lucide-truck',
    title: 'Cliente que vai mudar de novo',
    text: 'O botão Novo transporte abre documentos em branco e guarda os do transporte anterior.',
  },
  '2026-12-27n-documentos': {
    kind: 'better',
    icon: 'i-lucide-file-signature',
    title: 'Contrato e inventário fáceis de conferir',
    text: 'Os dados lidos aparecem ao lado de cada documento, o envio é ao vivo e cada aviso da conversa tem a sua cara.',
  },
  '2026-12-27o-visual': {
    kind: 'fix',
    icon: 'i-lucide-sparkles',
    title: 'Telas de documentos mais caprichadas',
    text: 'O envio aparece na hora do clique e fotos com legenda ficam do tamanho certo na conversa.',
  },
  '2026-12-27p-avisos': {
    kind: 'fix',
    icon: 'i-lucide-bell-ring',
    title: 'Os últimos avisos não somem mais',
    text: 'Contrato assinado, pagamento e cancelamento aparecem sempre que a conversa é aberta.',
  },
  '2026-12-27q-salvar': {
    kind: 'fix',
    icon: 'i-lucide-save',
    title: 'Novo transporte começa do zero',
    text: 'O que ficou sem salvar no perfil não passa mais para o transporte novo do cliente.',
  },
  '2026-12-27r-audio': {
    kind: 'better',
    icon: 'i-lucide-mic',
    title: 'Áudio rápido e comprovante lido sozinho',
    text: 'Os arquivos do cliente chegam sem fila, e o comprovante marca a parcela mesmo sem texto.',
  },
  '2026-12-27s-vinculo': {
    kind: 'new',
    icon: 'i-lucide-users-round',
    title: 'Uma pessoa cotou, outra veio fechar',
    text: 'O chat liga as duas conversas da mesma mudança e mostra quanto já foi cotado.',
  },
  '2026-12-27t-rolagem': {
    kind: 'fix',
    icon: 'i-lucide-mouse',
    title: 'A conversa não desce mais sozinha',
    text: 'Role para cima à vontade: a tela fica onde você está lendo, mesmo carregando.',
  },
  '2026-12-27u-resposta': {
    kind: 'better',
    icon: 'i-lucide-message-circle-reply',
    title: 'O aviso some quando você responde',
    text: 'Precisa de uma pessoa sai sozinho com a resposta e não volta pelo mesmo motivo.',
  },
  '2026-12-27v-desistiu': {
    kind: 'new',
    icon: 'i-lucide-ban',
    title: 'Cliente desistiu depois de fechar',
    text: 'Um botão tira o frete das cobranças, cuida do sinal e deixa a mensagem pronta.',
  },
  '2026-12-27w-simulacao': {
    kind: 'new',
    icon: 'i-lucide-truck',
    title: 'A mudança dentro do caminhão, em 3D',
    text: 'O botão Simulação, no perfil, mostra os itens do cliente arrumados no baú.',
  },
  '2026-12-28a-etiquetas': {
    kind: 'better',
    icon: 'i-lucide-tags',
    title: 'Etiquetas que não perdem cliente',
    text: 'Quem adia vai para Mudança futura, e quem achou caro e sumiu chega ao Kelvin.',
  },
  '2026-12-28b-fechar': {
    kind: 'better',
    icon: 'i-lucide-handshake',
    title: 'Quer fechar chama o Caio na hora',
    text: 'Vale mesmo quando o cliente está com a etiqueta KELVIN.',
  },
  '2026-12-28c-parar': {
    kind: 'new',
    icon: 'i-lucide-bell-off',
    title: 'Botão para parar de cobrar assinatura',
    text: 'O aviso daquele documento some para toda a equipe.',
  },
  '2026-12-28d-espera': {
    kind: 'new',
    icon: 'i-lucide-alarm-clock',
    title: 'Aviso de cliente esperando o Caio',
    text: 'Vai para o WhatsApp dele com o tempo de espera de cada um.',
  },
  '2026-12-28e-contrato': {
    kind: 'better',
    icon: 'i-lucide-file-signature',
    title: 'Fazer contrato com um clique',
    text: 'O cliente manda o documento, em PDF ou foto, e o contrato abre preenchido.',
  },
  '2026-12-28f-sem-contrato': {
    kind: 'fix',
    icon: 'i-lucide-file-warning',
    title: 'Ninguém fica esperando contrato',
    text: 'Quem mandou os dados e está sem contrato chama o Caio, até nos Arquivados.',
  },
  '2026-12-28g-concluido': {
    kind: 'better',
    icon: 'i-lucide-badge-check',
    title: 'Último pagamento abre a pergunta',
    text: 'O chat pergunta se o frete acabou e muda para Finalizados com um clique.',
  },
  '2026-12-28h-parcial': {
    kind: 'better',
    icon: 'i-lucide-circle-dollar-sign',
    title: 'Pagamento parcial à vista',
    text: 'A conversa e o topo mostram quanto entrou e quanto ainda falta.',
  },
  '2026-12-28i-servicos': {
    kind: 'fix',
    icon: 'i-lucide-wrench',
    title: 'Tirar serviços no contrato',
    text: 'Ajudantes, montagem e valor ficam iguais no perfil e no contrato.',
  },
  '2026-12-28j-motorista': {
    kind: 'better',
    icon: 'i-lucide-hand-coins',
    title: 'Valor do motorista em todo lugar',
    text: 'O inventário pede o valor, e trocar em um lugar muda em todos.',
  },
  '2026-12-29a-continua': {
    kind: 'new',
    icon: 'i-lucide-arrow-right-left',
    title: 'A IA chama quem vai continuar',
    text: 'O cliente passa o número da esposa ou do marido e o atendimento segue por lá.',
  },
  '2026-12-29b-roteiro': {
    kind: 'better',
    icon: 'i-lucide-list-checks',
    title: 'Vínculo com passo a passo ao vivo',
    text: 'Ligue duas pessoas à mão e veja cada parte, com o resumo das duas conversas.',
  },
  '2026-12-29c-parcela': {
    kind: 'fix',
    icon: 'i-lucide-badge-check',
    title: 'Pagamento na parcela certa',
    text: 'Pix completo não aparece mais como parcial da parcela seguinte.',
  },
  '2026-12-29d-comprovantes': {
    kind: 'new',
    icon: 'i-lucide-receipt',
    title: 'Comprovantes no Financeiro',
    text: 'A foto ou o PDF do pagamento aparece na parcela que ele pagou.',
  },
  '2026-12-31-rottachat': {
    kind: 'better',
    icon: 'i-lucide-smartphone',
    title: 'Nome e ícone novos: RottaChat',
    text: 'O mesmo chat, com outro nome e um ícone novo no celular e no navegador.',
  },
  '2026-12-31b-celular': {
    kind: 'better',
    icon: 'i-lucide-smartphone',
    title: 'Celular com a tela livre',
    text: 'Os avisos não cobrem mais a busca nem os botões, e a conversa ganhou espaço.',
  },
  '2027-01-01a-por-fora': {
    kind: 'new',
    icon: 'i-lucide-pen-line',
    title: 'Contrato assinado pelo GOV.BR',
    text: 'Quando o cliente assina por fora, você marca o contrato e a cobrança é liberada.',
  },
};

const DAY = 86400000;
const TIME_ZONE = 'America/Sao_Paulo';
export const dayOf = id => id.slice(0, 10);
const todayIs = now =>
  new Intl.DateTimeFormat('en-CA', { timeZone: TIME_ZONE }).format(now);
export const daysAgo = (id, now = new Date()) =>
  Math.round((Date.parse(todayIs(now)) - Date.parse(dayOf(id))) / DAY);

// "Hoje, 24 de dezembro", "Ontem, 23 de dezembro", "20 de dezembro".
export const dayName = (id, now = new Date()) => {
  const day = new Intl.DateTimeFormat('pt-BR', {
    timeZone: 'UTC',
    day: 'numeric',
    month: 'long',
  }).format(new Date(`${dayOf(id)}T12:00:00Z`));
  const near = ['Hoje', 'Ontem'][daysAgo(id, now)];
  return near ? `${near}, ${day}` : day;
};
