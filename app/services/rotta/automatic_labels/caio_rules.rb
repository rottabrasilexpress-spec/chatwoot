# Text rules for the Caio Atenção label.
#
# Pure functions over what the client wrote: no database, no network. Each
# signal has a category (why the client needs Caio) and a reach:
#   any    applies in every phase of the conversation (closing, document,
#          payment, contract, complaint, asking for a person);
#   post   applies once a quote was sent (negotiation, interest);
#   check  applies once a quote was sent, after the AI confirms it
#          (commercial doubts, which the assistant often answers by itself).
# A revision of the quote (other items, helpers, dates, addresses) is not for
# Caio: the assistant collects the changes and sends a new pre-quote, and
# KELVIN comes with it. It has its own reach, so no Caio rule picks it up.
class Rotta::AutomaticLabels::CaioRules
  CATEGORIES = {
    'quer_fechar' => 'Cliente quer fechar',
    'quer_fechar_com_empecilho' => 'Cliente quer fechar, mas apontou um empecilho',
    'documento' => 'Cliente enviou um documento',
    'comprovante' => 'Cliente enviou um comprovante de pagamento',
    'pediu_atendente' => 'Cliente pediu para falar com uma pessoa',
    'pagamento' => 'Cliente falou de pagamento',
    'contrato' => 'Cliente falou de contrato ou documentos',
    'reclamacao' => 'Cliente fez uma reclamação ou cobrança',
    'negociacao' => 'Cliente está negociando o valor',
    'revisao_orcamento' => 'Cliente pediu para refazer ou ajustar o orçamento',
    'interesse' => 'Cliente demonstrou interesse no orçamento',
    'aceite' => 'Cliente aceitou a proposta',
    'duvida_comercial' => 'Cliente tem dúvida sobre o orçamento',
    'remarcacao' => 'Cliente quer remarcar ou mudar a data',
    'audio' => 'Cliente mandou áudio depois do orçamento',
    'sem_resposta' => 'Cliente perguntou e ficou sem resposta',
    'retorno_arquivado' => 'Cliente voltou depois de arquivado',
    'sem_contrato' => 'Cliente acha que está fechado, mas o contrato não foi feito',
    'ia' => 'A IA identificou que o cliente precisa do Caio'
  }.freeze

  ANY = 'any'.freeze
  POST = 'post'.freeze
  CHECK = 'check'.freeze
  ASSISTANT = 'assistant'.freeze

  # decline: the client refuses the move. refusal_words: the words of a
  # refusal are there, maybe about something else (see #goes_on?).
  Analysis = Struct.new(:text, :signals, :ack, :greeting, :decline, :refusal_words, :deferral, :auto_reply, :question,
                        :acceptance, :hint, :chase, keyword_init: true) do
    def categories(*reaches)
      signals.select { |_, reach| reaches.empty? || reaches.include?(reach) }.map(&:first).uniq
    end

    # No letters or digits: "", ".", emoji.
    def empty?
      !text.to_s.match?(/[a-z0-9]/)
    end

    # The client asked to redo or adjust the quote: the assistant does it.
    def revision?
      categories(ASSISTANT).include?('revisao_orcamento')
    end

    # Nothing in the text that a person needs to act on. A "vou pensar"
    # outweighs a passing question or a polite "gostei".
    def idle?
      empty? || ack || decline || (deferral && (categories(ANY, POST, ASSISTANT) - ['interesse']).empty?)
    end
  end

  # Words that, alone, carry no request: thanks, confirmations of receipt.
  ACK_TOKENS = %w[
    ok okay okey okk ook blz beleza certo certinho perfeito otimo otima show combinado entendi entendido entendida
    recebi recebido recebida obrigado obrigada obrigadao obg brigado brigada vlw valeu grato grata agradeco
    agradecemos agradecida agradecido ta to tudo bem bom boa joia legal top tranquilo tranquila disponha amem
    igualmente abraco abracos muito mt mto aguardo aguardando fico no na pelo pela pelos pelas o a os as e eu de nada
    atencao contato orcamento retorno informacao informacoes mensagem resposta deus abencoe sucesso tenha um uma
    dia tarde noite semana sim isso verdade claro ah ahh kk kkk kkkk haha rs rsrs
    pessoal gente galera forte beijo beijos bj bjs sorte tchau ate logo por pra voces vcs
    feliz natal ano novo boas festas pascoa prospero felicidades
  ].to_set.freeze
  # Only inside a thanks: "obrigada mesmo pelo carinho, bom trabalho". Alone,
  # "isso mesmo" or "por gentileza" may still answer a question.
  THANKS_TOKENS = %w[
    mesmo carinho trabalho gentileza paciencia compreensao ajuda educacao consideracao sua seu vc voce
  ].to_set.freeze
  THANKS = /\b(?:obrigad[oa]s?|obg|brigad[oa]|agradec\w*|valeu|vlw|grat[oa])\b/
  GREETING_TOKENS = %w[
    oi oii oiii oie oiee ola opa bom boa dia tarde noite tudo bem e voce vc vcs voces como vai com td tb tbm sr sra
    pessoal gente ai prazo tranquilo otimo qridos queridos amigo amiga
  ].to_set.freeze

  FECHAR = 'fech(?:ar|armos|amos|o|a|ou)\b(?!\s+(?:a|o|minha|meu|nossa|nosso)\s+' \
           '(?:casa|ap\w*|imovel|loja|porta|janela|conta|mes|semana|aluguel|compra|venda|contrato\s+de\s+aluguel))'.freeze
  # Used inside /x patterns, so spaces are written as \s.
  CLOSE_VERB = "(?:#{FECHAR}|contrat(?:ar|armos|o|amos)|reserv(?:ar|armos|o|a)|agend(?:ar|armos|o|a)|" \
               'seguir|prosseguir|dar\s+continuidade|dar\s+andamento|fazer\s+com\s+voces|' \
               'garantir\s+(?:a|minha|nossa)\s+(?:data|vaga|reserva))'.freeze

  CLOSING = /
    \b(?:quero|queremos|vou|vamos|podemos|posso|gostaria\ de|gostariamos\ de|decidi|decidimos|bora|ja\ quero|
         quero\ muito|queria|queriamos|da\ pra|da\ para|consigo|precisamos|preciso)\s+(?:\w+\s+){0,2}#{CLOSE_VERB}\b|
    \b(?:pra|para|p)\s+(?:a\ gente\ |nos\ |eu\ )?(?:#{FECHAR}|contrat(?:ar|armos)|fazer\s+com\s+voces)\b|
    \b(?:pode\ fechar|pode\ agendar|pode\ reservar|pode\ marcar|vamos\ fechar|bora\ fechar|negocio\ fechado)\b|
    \b(?:fico|ficamos|vou\ ficar|vamos\ ficar|quero|queremos|vou\ querer|vamos\ querer|escolho|escolhi|escolhemos|
         prefiro|preferimos|vou\ de|vamos\ de)\s+
       (?:com\s+)?(?:a\ |o\ )?(?:opcao|proposta|orcamento|plano|primeira|segunda|terceira|op)\b
  /x
  # Acceptance words only mean closing once there is a quote to accept.
  ACCEPT_WORDS = /
    \A(?:ta\ |esta\ )?fechad[oa](?!\ com)\b|\A(?:eu\ )?topo(?:\ sim)?[\s!.]*\z|\btopamos\b|
    \b(?:aceito|aceitamos|aprovo|aprovamos|aprovado|confirmo|confirmamos|ta\ fechado|esta\ fechado|
         pode\ seguir|pode\ prosseguir|pode\ confirmar|vamos\ nessa|fechado\ entao|entao\ fechado|fechamos|fechou)\b
  /x
  INTEREST = /\b(?:tenho\ interesse|temos\ interesse|gostei\ (?:muito\ )?(?:do|da|dos)\ (?:orcamento|proposta|valor|valores|atendimento)|
                  orcamento\ (?:ficou\ )?(?:dentro|bom|otimo|justo)|valor\ (?:ficou\ )?(?:bom|otimo|justo|dentro)|
                  gostei|interessad[oa]s?|quero\ sim|vamos\ sim|faremos\ com\ voces|vou\ fazer\ com\ voces)\b/x
  OBSTACLE = /
    \b(?:mas|porem|so\ que|apenas|entretanto|contudo|infelizmente|todavia|
         nao\ (?:consegui|consigo|conseguimos|tenho|temos|da|cabe|vai\ dar|deu|recebi|caiu)|
         sem\ (?:condic\w*|dinheiro|grana)|ainda\ nao|car[oa]|acima|alto|apertad\w*|dificil|complicad\w*|
         esperar|aguardar|depois\ d[aoe]|so\ (?:no|na|em|depois|a\ partir|quando)|(?:mes|semana|ano)\ que\ vem|
         proxim[oa]\ (?:mes|semana|ano)|janeiro|fevereiro|marco|abril|maio|junho|julho|agosto|setembro|outubro|
         novembro|dezembro|salario|receber|pagamento\ (?:cai|entra)|entrada|sinal|desconto|parcel\w*)\b
  /x
  HUMAN = /
    \b(?:(?:falar|conversar|atendid[oa]|atendimento|contato)\s+(?:com|por|pelo|pela|do|da)\s+(?:(?:um|uma|o|a|algum|alguem)\s+)?
         (?:pessoa|human[oa]|atendente|caio|responsavel|gerente|vendedor|dono|consultor|especialista|alguem|setor|telefone)|
       (?:chama|chame|passa|passe|transfere|transfira)\s+(?:(?:o|a|para|pro|pra)\s+)?(?:o\ |a\ )?(?:caio|human[oa]|atendente|responsavel|gerente)|
       (?:me|pode\ me|podem\ me|poderia\ me)\s+(?:liga|ligar|ligue|chama\ no\ telefone)|ligar\ (?:pra|para)\ mim|
       e\ (?:um\ )?robo|voce\ e\ (?:um\ )?robo|tem\ alguem\ (?:humano\ |de\ verdade\ )?(?:ai|ae|disponivel)|falar\ com\ alguem|
       atendente\ humano|alguem\ humano|pessoa\ (?:de\ verdade|real)|(?:liga|ligar|ligue|liguem)\ (?:pra|para|p)\ mim|
       urgente|urgencia|com\ urgencia)\b
  /x
  PAYMENT = /
    \b(?:chave\ (?:do\ |de\ )?pix|qual\ (?:e\ )?(?:o\ |a\ )?(?:pix|chave)|manda\ (?:o\ |a\ )?(?:pix|chave)|
       (?:pix|conta|dados)\ (?:de\ voces|da\ empresa|da\ rotta|bancarios?)|dados\ (?:bancarios|(?:para|pra|p)\ (?:o\ |a\ )?(?:pagamento|deposito|transferencia|pix))|
       (?:pix|pagamento|pagar|deposito)\ (?:do|da|de)\ (?:sinal|entrada|reserva)|(?:sinal|entrada)\ (?:via|no|por|pelo)\ pix|
       como\ (?:\w+\ ){0,3}(?:pago|pagar|pagamos|pagamento|deposit\w*|transfer\w*)|
       (?:fiz|fizemos|realizei|efetuei|mandei|enviei|segue|seguem|ja\ fiz|acabei\ de\ fazer)\s+(?:o\ |a\ )?(?:pix|pagamento|deposito|transferencia|comprovante|sinal)|
       comprovante|paguei|pagamos|link\ (?:de|do|para|pra)\ pagamento|boleto)\b
  /x
  PAYMENT_CHOICE = /\A(?:(?:e|vai\ ser|sera|seria|prefiro|pode\ ser|vou\ pagar|pago|pagamento)\s+)*(?:no|via|pelo|por|em|de)?\s*
                    (?:pix|cartao(?:\ de\ credito|\ de\ debito)?|credito|debito|a\ vista|boleto|dinheiro|parcelado|transferencia)\b/x
  # "Nota fiscal" alone is often the invoice of a vehicle being shipped: only
  # asking for the service's invoice counts.
  CONTRACT = /\b(?:contrato|contratacao|assinatura|assinar|assinad[oa]|termo\ de\ servico|
                  (?:emitir|emite|emissao\ d[ae]|mandar|manda|enviar|envia)\ (?:a\ )?(?:nota|nf|nfe)(?!\ d[aoe]\ (?:moto|carro|veiculo)))\b/x
  RESCHEDULE = /\b(?:remarc\w*|reagend\w*|(?:mudar|trocar|alterar)\ (?:a\ )?data|adiar\ a\ (?:mudanca|data|coleta)|
                    antecipar\ a\ (?:mudanca|data|coleta))\b/x
  DOCUMENTS = /\b(?:rg|cpf|cnh|cnpj|identidade|documentos?|comprovante\ de\ (?:residencia|endereco))\b/
  DOCUMENT_ACTION = /\b(?:mand\w*|envi\w*|segue|seguem|anex\w*|precis\w*|quais|qual|onde|passo|passar|aqui\ esta|ta\ ai|esta\ ai)\b/
  # Said before closing, these describe the client's own furniture ("a geladeira
  # está quebrada, essa não vai"); after it, what happened on the way.
  DAMAGE = /\b(?:quebr(?:ou|aram|ado|ada|ados|adas)|danific\w*|riscad\w*|amassad\w*)\b/
  COMPLAINT = /
    \b(?:reclama\w*|absurdo|descaso|pessimo|horrivel|falta\ de\ respeito|enganad\w*|golpe|procon|reclame\ aqui|
       ninguem\ (?:me\ )?(?:responde|atende|retorna)|
       (?:voces|vcs|vc|voce)\ nao\ (?:me\ )?(?:respondem|responde|atendem|atende|retornam|retorna)|
       ate\ agora\ nada[\s!.?]*\z|nada\ ate\ agora|
       ainda\ (?:estou|to|tou|estamos)\ (?:esperando|aguardando)\ (?:o\ |a\ |seu\ |sua\ |pelo\ |pela\ )?
         (?:valor|orcamento|retorno|resposta|proposta|cotacao|contato)(?!\ d[aoe]s?\ (?!voces|vcs|vc|rotta|empresa))|nao\ (?:me\ )?(?:responderam|retornaram|deram\ retorno)|
       (?:estou|to|tou|estamos|fico|fiquei)\ (?:esperando|aguardando)\ (?:ha|faz|desde|ate\ agora|(?:resposta|retorno)
         (?!\ d[aoe]s?\ (?!voces|vcs|vc|rotta|empresa)))|
       ja\ (?:mandei|perguntei|falei|pedi)\ (?:\w+\ ){0,3}(?:vezes|antes|ontem)|atrasad\w*|atraso|
       quebr(?:ou|aram|ado|ada|ados|adas)|danific\w*|riscad\w*|amassad\w*|sumiu|sumiram|extravi\w*|
       nao\ (?:chegou|chegaram|apareceu|apareceram|vieram|veio)|cade\ (?:o|a|os|as|meu|minha|meus|minhas)\b|
       (?:tem\ |teve\ )?(?:algum|alguma)\ (?:retorno|novidade|resposta|posicao|posicionamento)|apress(?:ar|a|em|asse)\b|
       nao\ (?:me\ )?(?:passaram|mandaram|enviaram|responderam|retornaram|falaram)\ (?:nada\ )?ate\ agora|
       ja\ (?:se\ )?(?:passaram|passou|faz|fazem)\ (?:mais\ de\ )?(?:\d+|um|uma|dois|duas|tres)\ ?(?:h|hs|hrs|horas?|dias?|semanas?)\b|
       (?:nao|ninguem)\ (?:me\ |mim\ )?(?:falou|falaram|passou|passaram|mandou|mandaram|enviou|enviaram|informou|informaram)\s+
         (?:o\ |a\ )?(?:valor|orcamento|preco|cotacao|proposta)|
       ainda\ (?:nao|n)\ (?:recebi|recebemos|chegou|veio|tive|tivemos)\ (?:o\ |a\ |nenhum\ |nenhuma\ )?
         (?:orcamento|valor|retorno|resposta|proposta|cotacao)|
       rastre(?:ar|amento|io)\ d[aoe]s?\ (?:minha|meu|mudanca|carga|entrega|frete|moto|carro)|
       como\ (?:faco|consigo|posso|faz)\ (?:pra\ |para\ )?(?:rastrear|acompanhar)|acompanhar\ (?:a\ |o\ )?(?:minha\ |meu\ )(?:mudanca|carga|entrega|frete)|
       onde\ (?:esta|ta|estao|tao)\ (?:a\ |o\ |as\ |os\ )?(?:minha|meu|minhas|meus)\ (?:mudanca|carga|entrega|moto|carro|coisas|moveis))
  /x
  # The client chases a price or quote already asked for, without an explicit
  # complaint. Caio is called only if nobody answers it in time.
  CHASE = /
    (?:\A|,\s|\A(?:oi|ola|bom\ dia|boa\ tarde|boa\ noite)\s)(?:e|sobre)\ (?:o\ |a\ )?(?:valor|orcamento|preco|cotacao|proposta)
      (?:\ (?:do|da)\ \w+)?[\s?!.]*\z|
    \b(?:valor\ do\ (?:meu\ |nosso\ )?orcamento\ (?:solicitado|pedido|que\ (?:pedi|solicitei))|
       (?:me\ )?passa\ (?:ai\ |pra\ mim\ )?(?:o\ |a\ )(?:valor|orcamento|preco|cotacao)|
       (?:conseguiu|conseguiram|conseguem|consegue)\ (?:ver|fazer|calcular|montar|me\ passar|passar)\ (?:o\ |a\ )?(?:valor|orcamento|cotacao)|
       (?:estou|to|tou|fico|ficamos|sigo|seguimos)\ no\ aguardo\ d[oa]\ (?:valor|orcamento|preco|cotacao|proposta)|
       (?:vao|vai|voces\ vao|vcs\ vao|vc\ vai)\ (?:me\ )?(?:mandar|passar|enviar)\ (?:o\ |a\ )?(?:valor|orcamento|preco|cotacao|proposta))
  /x
  NEGOTIATION = /
    \b(?:(?:ta|esta|ficou|achei|acho|meio|muito|bem|um\ pouco|bastante)\s+(?:muito\ |bem\ |um\ pouco\ |meio\ )?car[oa]|
       car[oa]\ demais|valor\ (?:ta\ |esta\ |ficou\ )?(?:alto|salgado|pesado|acima)|acima\ do\ (?:que|meu|nosso|esperado)|
       fora\ do\ (?:meu|nosso)\ orcamento|nao\ (?:cabe|consigo\ pagar|tenho\ esse\ valor)|cabe\ n[ao]s?\ (?:meu|minhas|nosso)|
       desconto|abatimento|abaixar|baixar\ (?:o|esse|um\ pouco)|consegue\ (?:baixar|melhorar|reduzir|fazer\ por|chegar|fazer\ mais\ barato)|
       (?:faz|faria|fazem|fecha|fecham|fazer)\ (?:por|em)\ (?:r\$\ ?)?\d|melhor\ (?:valor|preco|condicao)|
       outra\ (?:empresa|transportadora)\ (?:me\ )?(?:cobrou|fez|passou|faz|cobra|ofereceu|orcou)|
       (?:tem\ como|da\ pra|da\ para|pode|podem|poderia|consegue|conseguem)\ (?:melhorar|baixar|reduzir|diminuir)|mais\ barato|valor\ menor|orcamento\ menor|
       condicoes|condicao\ melhor|negociar|negociacao|inacessivel|
       (?:fora|acima)\ do\ (?:meu|nosso)\ (?:orcamento|bolso)|(?:so|ate)\ (?:consigo|posso|tenho)\ (?:pagar\ )?(?:ate\ )?r?\$?\s?\d|
       ficou\ (?:muito\ |bem\ |um\ pouco\ |meio\ )?(?:alto|salgado|pesado|puxado)|(?:ta|esta|muito|meio)\ (?:alto|salgado|puxado)|
       nao\ (?:deu|da|cabe)\ (?:pra|para)\ (?:mim|nos|gente|a\ gente)|
       saiu\ (?:um\ pouco\ |bem\ |muito\ )?(?:do|acima\ do|fora\ do)\ (?:que|meu|nosso))\b
  /x
  # Asking for a lower price is a negotiation even inside a revision request.
  DISCOUNT = /\b(?:desconto|abatimento|negoci\w*|contraproposta)\b/
  REVISION_ACTION = /\b(?:atualiz|recalcul|retific|revis|reajust|alter|ajust|refaz|refac|corrig|corrij|mud|troc|inclu|adicion|acrescent|retir|tir|remov|coloc)\w*/
  QUOTE_TOPIC = /\b(?:orcamentos?|cotacao|proposta|precos?|valor(?:es)?|frete|custos?|taxas?)\b/
  SCOPE_TOPIC = /\b(?:ajudantes?|montagem|desmontagem|embalagem|embalar|inventario|itens?|moveis|movel|caixas?|moto|carro|data|datas|origem|destino|endereco|rota|seguro|caminhao)\b/
  # "Coloca pra mim sem ajudante", "tira a montagem": a change to the service
  # quoted, even without the word "orçamento".
  SERVICE_CHANGE = /\b(?:sem|com|mais|menos|tir\w*|retir\w*|inclu\w*|acrescent\w*|adicion\w*|coloc\w*|bot\w*|poe|ponha)\s+
                    (?:(?:o|os|a|as|um|uma|dois|duas|tres|quatro|\d+)\s+)?(?:ajudantes?|montagem|desmontagem|embalagem|seguro)\b/x
  NEW_QUOTE = /\b(?:novo\ orcamento|nova\ cotacao|nova\ proposta|outro\ orcamento|orcamento\ (?:novo|atualizado|revisado)|recalcul\w*)\b/x
  DECLINED_REVISION = /\bnao\s+(?:precis[ao]|quero|gostaria|vamos|pode|e\ necessario|e\ para)\s+(?:de\s+)?(?:um\s+|uma\s+)?(?:#{REVISION_ACTION}|novo|nova)/x
  COMMERCIAL = /
    \b(?:valor(?:es)?|precos?|descontos?|pagamento|pix|boleto|cartao|sinal|entrada|parcel\w*|a\ vista|taxas?|juros|
       ajudantes?|montagem|desmontagem|embalagem|servicos?|prazo|entrega|coleta|datas?|que\ dia|qual\ dia|no\ dia\ \d+|disponibil\w*|vagas?|
       reserva|agendamento|orcamentos?|proposta|contrato|contratacao|seguro|caminhao|bau|motorista|horario|
       inclus[oa]s?|incluid[oa]s?|inclui)\b
  /x
  QUESTION = /
    \?|\b(?:qual|quais|quanto|quantos|quantas|quando|como|onde|sera\ que|tem\ como|da\ pra|da\ para|consegue|conseguem|
         conseguiria|podem|poderia|poderiam|inclui|incluso|inclusa|esta\ incluso|ta\ incluso|e\ com|vem\ com|seria\ possivel|
         e\ possivel|gostaria\ de\ saber|queria\ saber|quero\ saber|preciso\ saber|tenho\ (?:uma\ )?duvida|
         fiquei\ (?:com\ )?(?:uma\ )?duvida|nao\ entendi|me\ (?:explica|informa|passa|diz|diga|confirma))\b
  /x
  SHORT_COMMERCIAL = /\b(?:tirar|esclarecer)\s+(?:umas?\s+|algumas\s+|duas\s+|minhas\s+)?duvidas?\b|\A(?:(?:e|o|a|no|na|e\ o|e\ a|e\ quanto\ ao?|sobre\ o|sobre\ a)\s+)*
                      (?:valor(?:es)?|precos?|desconto|prazo|datas?|disponibilidade|em\ quantas\ (?:vezes|parcelas)|a\ vista|pix|
                         pagamento|parcelamento|seguro|com\ (?:os\ )?ajudantes|sem\ (?:a\ )?montagem|com\ (?:a\ )?montagem)[\s?!.]*\z/x
  DECLINE = /
    \b(?:nao\ (?:tenho|temos)\ (?:mais\ )?interesse|sem\ interesse|desisti\w*|fech(?:ei|amos)\ com\ outr\w*|
       (?:ja\ )?contratei\ outr\w*|ja\ (?:contratei|contratamos|fiz\ a\ mudanca|resolvi|resolvemos|consegui\ outr\w*)|
       nao\ (?:vou|vamos)\ (?:mais\ )?(?:precisar|fazer|seguir|prosseguir|continuar)|
       nao\ (?:vou|vamos|iremos|vai|quero|queremos)\ (?:mais\ )?(?:fech|contrat)\w*|
       (?:vou|vamos)\ (?:fechar|contratar|ficar)\ com\ (?:um|uma|outr|ele|ela|eles|elas)\w*|nao\ (?:preciso|precisamos)\ mais|
       nao\ vai\ (?:mais\ )?(?:dar|rolar)|vou\ deixar\ (?:pra|para)\ (?:la|outra)|pode(?:mos)?\ (?:estar\ )?(?:cancel|desconsider|encerr)\w*|nao\ (?:vou|vamos)\ acabar\ precisando|
       nao\ (?:quero|queremos)\ (?:mais|fechar|contratar|seguir|prosseguir)|ficou\ inviavel|inviavel|optamos\ por\ outr\w*|
       ja\ (?:fechamos|fechei|fechou|esta\ fechad[oa]|ta\ fechad[oa]|contratamos|contratei|consegui|conseguimos|arrumei|achei)|
       (?:fechei|fechamos|fechado|fechada|contratei|contratamos)\ com\ (?:a\ |o\ |uma\ |um\ )?(?!voces\b|vcs\b|vc\b|rotta\b)[a-z]+|
       (?:consegui|conseguimos|achei|achamos|encontrei|encontramos|arrumei|arrumamos)\ (?:um\ |uma\ |outro\ |outra\ )?
         (?:frete|empresa|mudanca|transportadora|orcamento|preco|valor|opcao|carreto|caminhao)|
       (?:ja|ate)\ (?:me\ )?mudei|mudei\ ja|ja\ (?:nos\ )?mudamos|ja\ fiz\ a\ mudanca|
       nao\ (?:ha|tem|existe)\ mais\ necessidade|sem\ necessidade|nao\ (?:e|eh|sera)\ mais\ necessari[oa]|
       (?:ao\ inves|em\ vez)\ d[eo]\ (?:fazer\ (?:a\ )?)?(?:mudanca|frete|transporte|mudar)|
       (?:vou|vamos|decidi|decidimos|resolvi|resolvemos)\ vender\ tudo|
       cancel\w*)\b
  /x
  # "Não quero" alone (with a greeting or a thanks at most). Inside a longer
  # message it may refuse an item of the quote, which is a revision.
  PLAIN_DECLINE = /\A(?:(?:bom\ dia|boa\ tarde|boa\ noite|oi|ola|obrigad[oa])[\s,.!]*)?nao,?\ (?:quero|queremos)(?:\ mais)?
                   [\s,.!]*(?:(?:obrigad[oa]|valeu|vlw|agradeco)[\s,.!]*)?\z/x
  DEFERRAL = /
    \baviso\s+(?:em\s+breve|depois|amanha|assim\s+que)|
    \b(?:vou|vamos|irei|iremos)\s+(?:pensar|ver|olhar|analisar|conversar|falar|verificar|consultar|decidir|avaliar|organizar|pesquisar)|
    \b(?:preciso|precisamos)\s+(?:ver|conversar|falar|pensar|analisar|consultar|decidir|avaliar|organizar)|
    \b(?:(?:te|lhe|vos|lhes)\s+)?(?:dou|darei|daremos|damos|trago)\s+(?:um\s+|o\s+)?retorno|
    \b(?:te|lhe)\s+(?:retorno|aviso|falo|chamo|procuro)\b|
    \b(?:qualquer\ coisa|quando\ (?:eu\ )?(?:precisar|tiver|decidir|definir))\b|
    \bmais\ (?:pra|para)\ frente\b|\bpor\ enquanto\b|\bdaqui\ (?:a\ )?(?:\d+|um|uma|uns|umas|alguns|algumas)\ (?:ano|anos|mes|meses)\b|
    \b(?:assim\ que|quando)\ (?:eu\ |a\ gente\ )?(?:resolver|souber|definir|decidir)\b|\bainda\ (?:estou|to|tou|estamos)\s+(?:vendo|pesquisando|cotando|decidindo|organizando)
  /x
  AUTO_REPLY = /
    \b(?:mensagem\ automatica|resposta\ automatica|atendimento\ automatico|estou\ ausente|estamos\ ausentes|
       em\ breve\ (?:retornaremos|responderemos|retornarei|responderei)|agradecemos\ (?:o\ )?(?:seu\ )?contato|
       obrigad[oa]\ por\ (?:entrar\ em\ contato|sua\ mensagem|aguardar))\b|
    \[\s*reacao\s*\]|\[ordermessage\]|
    # A reaction arrives as "**Reply:** ❤️ Reagiu a uma mensagem", even one the
    # company sent from Chatwoot: it never says anything.
    \breagiu\ a\ uma\ mensagem\b|
    \b(?:seu\ numero\ pode\ ser|realizar\ uma\ recarga|recarga|nossos\ pacotes|clique\ no\ link|
       fazemos\ passeios|conheca\ (?:nossos|nossa|nosso))\b
  /x
  # Auto replies write this, and so do clients: "no momento estou sem dinheiro,
  # faz por 2 mil?", "qual o horário de atendimento de vocês?". See #auto_reply?.
  MAYBE_AUTO_REPLY = /\b(?:no\ momento\ (?:nao\ )?(?:estou|estamos|posso|podemos)|fora\ do\ (?:nosso\ )?horario|
                         horario\ de\ atendimento|oferecemos|cupom)\b/x
  COMPANY_VOICE = /\b(?:noss[oa]s?\ (?:horario|atendimento|equipe|servicos?|produtos?|loja|site|canais)|digite|deixe\ (?:a\ |sua\ )?mensagem|
                      assim\ que\ possivel|retorn(?:o|arei|aremos)|respond(?:erei|eremos)|segunda\ a\ (?:sexta|sabado))\b/x
  ACCEPTANCE = /\A(?:(?:sim|pode|pode\ sim|pode\ ser|fechado|bora|vamos|combinado|ok|okay|isso|isso\ mesmo|perfeito|claro|
                       com\ certeza|quero|quero\ sim|aceito|confirmo|confirmado|beleza|certo|pode\ seguir|pode\ fazer|
                       pode\ mandar|manda|top|show|otimo|a\ primeira|a\ segunda|a\ terceira|opcao\ \d|op\ \d|\d)[\s,.!]*)+\z/x
  HINT = /\b(?:fech\w*|contrat\w*|reserv\w*|agend\w*|pagamento|pagar|pix|document\w*|desconto|car[oa]|cancel\w*|assin\w*|sinal|caio)\b/
  # 27/12 (#6953): the client sent both addresses "pra seguir com o contrato" and
  # nobody called Caio, because an address alone reads as data for a quote. What
  # the company asked for tells one from the other.
  CONTRACT_ASK = /
    \b(?:montar|seguir|prosseguir|continuar|fazer|gerar|preparar|emitir|fechar|formalizar)\s(?:\w+\s){0,3}contrato\b|
    \b(?:pro|para\ o|pra\ o|no|do)\ contrato\b
  /x
  CONTRACT_NEEDS = /\b(?:enderecos?|documentos?|foto|cpf|rg|cnh|nome\ completo)\b/
  CONTRACT_DATA = /
    \b(?:rua|av|avenida|travessa|estrada|rodovia|alameda|praca|quadra|servidao|condominio|loteamento)\b.{2,90}\d|
    \b\d{5}-?\d{3}\b|\b\d{3}\.?\d{3}\.?\d{3}-?\d{2}\b|\benderecos?\ (?:completo\ )?(?:de|da|do)\ (?:origem|destino|coleta|entrega)\b
  /x
  CONTRACT_PROMISE = /
    \b(?:vou\ (?:te\ |lhe\ |ja\ )?(?:mandar|enviar|passar|providenciar|separar)|(?:te|lhe|ja|logo)\ (?:te\ )?(?:mando|envio|passo)|
       (?:mando|envio|passo)\ (?:\w+\ ){0,3}(?:ja|hoje|amanha|logo|depois|mais\ tarde|a\ noite|pra\ vc|pra\ voce|para\ voce|pra\ vcs))\b|
    \b(?:assim\ que|quando|daqui\ a\ pouco|hoje|amanha|mais\ tarde|a\ noite)\b.{0,60}\b(?:mando|envio|passo|mandarei|enviarei)\b
  /x
  QUOTED_MARKER = /\[\s*mensagem\s+n[aã]o\s+encontrada[^\]]*\]/i
  # "✏️ [Mensagem editada]" at the end of what he wrote, and a sticker alone.
  STICKER = /\A\s*\[\s*sticker\s*\]\s*\z/i
  WHATSAPP_MARK = /\[\s*(?:mensagem\s+editada|sticker)\s*\]/i

  def self.analyze(content)
    new(content).analyze
  end

  # Strips what the client did not write: quoted replies ("> ...") and the
  # marks WhatsApp adds by itself.
  def self.clean(content)
    content.to_s.lines.reject { |line| line.lstrip.start_with?('>') }.join("\n").gsub(QUOTED_MARKER, ' ').gsub(WHATSAPP_MARK, ' ').strip
  end

  # The company asked for what the contract needs.
  def self.contract_ask?(company_content)
    text = normalize(company_content)
    text.match?(CONTRACT_ASK) && text.match?(CONTRACT_NEEDS)
  end

  # The client answered it: :dados, :promessa ("assim que chegar em casa mando") or nil.
  def self.contract_answer(text)
    return :dados if text.match?(CONTRACT_DATA)

    # "Vou passar o número para ele": not to us.
    :promessa if text.match?(CONTRACT_PROMISE) && !text.match?(/\b(?:para|pra|pro)\ (?:o\ |a\ )?(?:el[ea]s?|meu|minha|pessoal)\b/)
  end

  # A complaint only because of a damage word.
  def self.only_damage?(text)
    text.match?(DAMAGE) && !text.gsub(DAMAGE, ' ').match?(COMPLAINT)
  end

  # Emoji become spaces, never "?", so they cannot look like questions.
  def self.normalize(content)
    I18n.transliterate(clean(content), replacement: ' ').downcase.gsub(/[*_~]/, ' ').gsub(/\s+/, ' ').strip
  end

  def initialize(content)
    @content = content
    @text = self.class.normalize(content)
  end

  def analyze
    t = @text
    signals = t.empty? ? [] : collect_signals(t)
    refusal_words = t.match?(DECLINE) || t.match?(PLAIN_DECLINE)
    decline = refusal_words && !goes_on?
    # A refusal keeps only what a person should still answer: a complaint, a
    # request for a person, or a price objection Caio can still counter.
    signals = signals.select { |category, _| %w[reclamacao pediu_atendente negociacao].include?(category) } if refusal_words
    signals = (signals + collect_signals(beyond_refusal)).uniq if refusal_words && !decline

    Analysis.new(
      text: t, signals: signals, decline: decline, refusal_words: refusal_words, deferral: t.match?(DEFERRAL), auto_reply: auto_reply?(signals),
      ack: ack_only?, greeting: greeting_only?, question: t.match?(QUESTION),
      acceptance: t.length <= 40 && t.match?(ACCEPTANCE), hint: t.match?(HINT),
      chase: t.length <= 120 && t.match?(CHASE)
    )
  end

  private

  # "Não vou precisar de ajudante, quero fechar", "já consegui o dinheiro do
  # sinal, quero pagar", "se não baixar eu não vou fechar": the words of a
  # refusal, but the client refuses something else or sets a condition. Only
  # RejectionRules tells a refusal of the move.
  def goes_on?
    refusal = Rotta::AutomaticLabels::RejectionRules.call(@content)
    return false if refusal.candidate?
    # "Meu esposo já fechou com vocês".
    return true if refusal.pattern == 'fechou_com_a_empresa'
    return true if @text.match?(Rotta::AutomaticLabels::RejectionRules::CONDITION) || @text.match?(DOCUMENTS)

    beyond_refusal.match?(HINT) || beyond_refusal.include?('?')
  end

  # What the message says besides the refusal itself.
  def beyond_refusal
    @beyond_refusal ||= @text.split(/[.!;,]+|(?<=\?)|\s(?:mas|porem|entao|e|pois|porque)\s/).reject { |part| part.match?(DECLINE) }
                             .map(&:strip).reject(&:empty?).join(', ')
  end

  # One of the words a client also writes is not enough: the message has to
  # sound like a company, or ask and want nothing.
  def auto_reply?(signals)
    return true if @text.match?(AUTO_REPLY)

    found = @text.scan(MAYBE_AUTO_REPLY).size
    return false if found.zero?
    return true if found > 1 || @text.match?(COMPANY_VOICE)

    !@text.include?('?') && signals.empty? && !@text.match?(HINT)
  end

  def collect_signals(text)
    signals = []
    closing = text.match?(CLOSING)
    obstacle = text.match?(OBSTACLE)
    interest = text.match?(INTEREST)
    signals << ['quer_fechar_com_empecilho', ANY] if closing && obstacle
    signals << ['quer_fechar', ANY] if closing && !obstacle
    signals << ['pediu_atendente', ANY] if text.match?(HUMAN)
    signals << ['reclamacao', ANY] if text.match?(COMPLAINT)
    signals << ['pagamento', ANY] if text.match?(PAYMENT)
    signals << ['contrato', ANY] if text.match?(CONTRACT) || (text.match?(DOCUMENTS) && text.match?(DOCUMENT_ACTION))
    signals << ['remarcacao', POST] if text.match?(RESCHEDULE)
    signals << ['quer_fechar', POST] if !closing && text.match?(ACCEPT_WORDS)
    # "Refaz sem ajudante, pra ficar mais barato" changes the service: a
    # revision. "Refaz mais barato" only asks for a lower price: a haggle.
    haggle = text.match?(DISCOUNT) || (text.match?(NEGOTIATION) && !text.match?(SCOPE_TOPIC))
    revision = revision_requested?(text) && !haggle
    signals << ['negociacao', POST] if text.match?(NEGOTIATION) && !revision
    signals << ['pagamento', POST] if text.match?(PAYMENT_CHOICE)
    signals << ['revisao_orcamento', ASSISTANT] if revision
    signals << ['quer_fechar_com_empecilho', POST] if interest && obstacle && !closing
    signals << ['interesse', POST] if interest && !obstacle && !closing && !revision
    signals << ['duvida_comercial', CHECK] if commercial_question?(text)
    signals
  end

  def tokens
    @tokens ||= @text.scan(/[a-z0-9]+/)
  end

  def ack_only?
    thanks = @text.match?(THANKS)
    tokens.any? && tokens.all? { |token| ACK_TOKENS.include?(token) || (thanks && THANKS_TOKENS.include?(token)) } &&
      !@text.include?('?')
  end

  def greeting_only?
    tokens.any? && tokens.all? { |token| GREETING_TOKENS.include?(token) || ACK_TOKENS.include?(token) }
  end

  def commercial_question?(text)
    return true if text.match?(SHORT_COMMERCIAL)

    text.match?(COMMERCIAL) && text.match?(QUESTION)
  end

  def revision_requested?(text)
    text.scan(/[^.!;?\n]+\??/).any? do |part|
      next false if part.match?(DECLINED_REVISION)

      topic = part.match?(QUOTE_TOPIC)
      scope = part.match?(SCOPE_TOPIC)
      part.match?(NEW_QUOTE) || part.match?(SERVICE_CHANGE) ||
        (topic && part.match?(/\b(?:atualiz|recalcul|retific|revis|reajust|refaz|refac|corrig)\w*/)) ||
        (part.match?(REVISION_ACTION) && topic && scope) ||
        (topic && part.match?(/\bquanto\s+(?:fica|ficaria|sai|sairia|custa|custaria)\b/) && (scope || part.match?(/\b(?:com|sem|se|mais|tambem)\b/)))
    end
  end
end
