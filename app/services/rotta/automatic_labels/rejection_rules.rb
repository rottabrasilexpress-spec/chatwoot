# First gate of the automatic archive of a client who refuses for good (see
# Rotta::AutomaticLabels::RejectionArchive). It finds the messages that look
# like a final refusal; the AI then confirms each one with the conversation.
#
# Built from the refusals clients actually wrote (December 2026): they closed
# with another company, no longer need the move, gave up, have no interest or
# ask not to receive messages. Pure functions: no database, no network.
#
# It is strict on purpose. An archived conversation stops every follow-up and
# is deleted later, so a doubt always keeps the conversation as it is:
#   - "não vou precisar de ajudante", "desisti de levar o rack", "cancelar o
#     sofá" change an item of the quote;
#   - "não vamos desistir não", "não cancela", "ainda não fechei com ninguém"
#     deny the refusal;
#   - "se vocês não derem retorno hoje vamos fechar com outra" is a condition;
#   - "achei caro", "fora do meu orçamento" alone are a price objection that
#     Caio can still counter;
#   - a question still waits for an answer.
# A refusal of the value ("por esse valor não dá", "não faremos o frete",
# "mesmo assim obrigada") goes to the AI, which reads whether the company had
# already answered the negotiation (a discount or a final value): then the
# negotiation is over and the client is archived.
class Rotta::AutomaticLabels::RejectionRules
  KINDS = {
    'fechou_com_outra' => 'Cliente fechou com outra empresa ou já resolveu a mudança',
    'nao_precisa_mais' => 'Cliente não precisa mais do serviço',
    'desistiu' => 'Cliente desistiu da mudança',
    'sem_interesse' => 'Cliente recusou a proposta',
    'pediu_para_parar' => 'Cliente pediu para não receber mais mensagens',
    'preco' => 'Cliente recusou por causa do valor'
  }.freeze

  # Longer messages mix a refusal with other subjects: the rules alone do not
  # read them (the AI does, see POSSIBLE).
  MAX_CHARS = 320
  MAX_POSSIBLE_CHARS = 800

  # Clients refuse in ways no list foresees: "já confirmei com outra
  # transportadora", "repensei e não vou mandar", "não, já resolvido", "minha
  # mãe já fechou com o serviço" stayed unarchived in December 2026 because the
  # patterns below did not have the verb. Any of these words is enough for the
  # AI to read the whole conversation: it decides, not the word.
  POSSIBLE = /
    \bn(?:ao|aum|n|em|enhum\w*|unca)\b|\bja\b|\boutr[ao]s?\b|\b(?:empresa|transportadora|prestador|parente|conhecid[oa]|amig[oa])\b|
    \b(?:fech|contrat|confirm|acert|combin|agend|escolh|opt|conseg|consig|resolv|arrum|encontr|ach(?:ei|amos)|desist|cancel|encerr|
         dispens|desconsider|decid|repens|suspend|agradec|imprevist|particular)\w*|
    \bmud(?:ei|amos|ou)\b|\bvend(?:i|eu|emos|er)\b|\b(?:vou|vai|vamos|vao)\ levar\ (?:tudo|pra\ mim|para\ mim|no|na|em|eu|por|de)\b|\b(?:infelizmente|sorte|mesmo\ assim|deix\w*|somente|apenas|era\ so|so\ (?:um|o)\ orcamento|sem\ interesse|
    parar?\ de|proxima|ficar\ aqui|por\ conta|consegui)\b
  /x

  OTHERS = '(?:outr[ao]s?|uma?\ (?:empresa|transportadora|pessoa|prestador|rapaz|transportador|frete|carreto|motorista|caminhao)|' \
           'a\ (?:empresa|transportadora)|o\ (?:rapaz|motorista)|empresa|transportadora|prestador|transportador|' \
           'parente|conhecido|amigo|vizinho|frete\ retorno)'.freeze
  # "Já resolvi", "já consegui, obrigada", "já consegui o frete": not "já
  # consegui liberar a documentação" or "já arrumei a lista".
  SETTLED = '(?=[\s,.!]*(?:\z|obrigad|obg|brigad|valeu|agradeco|mesmo|muito|aqui|ja\b|por\ aqui|um\b|uma\b|outr|alguem|alguns|' \
            'com\ outr|e\ fechei|resolver|fechar|mudar|(?:o|meu|um)\ (?:frete|transporte|carreto|caminhao|problema)|' \
            'a\ (?:questao|mudanca)))'.freeze

  CLOSED_ELSEWHERE = /
    \b(?:fechei|fechamos|fechou|fechar|fechando|contratei|contratamos|contratou|contratar|contratando|alinhamos|optei|optamos|
         optando|seguir|segui|seguimos|seguindo|finalizei|realizei|resolvi|avancar|avancamos|fiz\ (?:o\ )?contrato|
         confirmei|confirmamos|confirmado|confirmada|acertei|acertamos|acertado|combinei|combinamos|combinado|agendei|agendamos|
         agendado|marquei|marcamos|escolhi|escolhemos|decidi|decidimos|assinei|assinamos)
      \ (?:a\ mudanca\ |o\ frete\ |o\ processo\ |o\ contrato\ |o\ transporte\ |o\ servico\ |tudo\ |ja\ )?
      (?:com|por|pela|pelo)\ #{OTHERS}|
    \b(?:fechei|fechamos|contratei|contratamos)\ (?:um|uma)\ (?:frete|transportadora|empresa|prestador|carreto|caminhao)|
    \b(?:ja|acabei|acabamos)\ (?:fechei|fechamos|fechando|contratei|contratamos|contratando)\b|
    \bja\ (?:fechei|fechamos|contratei|contratamos)\b|
    \bja\ (?:resolvi|resolvemos|consegui|conseguimos|arrumei|arrumamos|encontrei)\b#{SETTLED}|
    \b(?:achei|achamos)\ (?:outr[oa]\b|(?:um|uma)\ (?:frete|transporte|empresa|transportadora|carreto|caminhao|pessoa|opcao|
                                                 (?:[a-z]+\ )?mais\ (?:barat\w*|em\ conta)))|
    \b(?:consegui|conseguimos|encontrei|encontramos|arrumei|arrumamos)\ (?:um|uma|outr[oa])\w*\b
      (?:\ [a-z]+){0,4}?\ (?:mais\ (?:barat\w*|em\ conta|acessivel|favoravel)|melhor|frete|transporte|empresa|transportadora|
                          carreto|caminhao|carro|valor|preco|orcamento|opcao|pessoa|retorno|precinho|operadora)\b|
    \b(?:consegui|conseguimos)\ (?:um|uma)\b[\s,.!]*(?:obrigad\w*|obg|valeu|agradeco|aqui|ja|\z)|
    \bja\ (?:fiz|realizei|finalizei|fizemos)\ (?:a\ |o\ |minha\ |meu\ |nossa\ |nosso\ )?(?:mudanca|frete|transporte|viagem|contratacao)\b|
    \bja\ fiz\b[\s,.!]*(?:obrigad\w*|obg|\z)|
    \b(?:ja|ate)\ (?:me\ |nos\ )?mud(?:ei|amos)\b|\bmudamos\ ontem\b|
    \bja\ (?:resolvi|resolvemos|consegui|conseguimos)\ (?:a\ questao|o\ problema|o\ transporte|a\ mudanca|o\ frete)\b|
    \boutra\ (?:empresa|transportadora|pessoa)\ (?:vai|ira)\ (?:levar|fazer)\b|
    \b(?:esposo|esposa|marido|mulher|mae|pai|filh[oa]|irmao?|familia)\ (?:ja\ )?(?:(?:fechou|contratou)\b|ja\ resolveu\b#{SETTLED})|
    \b(?:vou|vamos|iremos|irei)\ (?:fechar|seguir|ficar)\ com\ #{OTHERS}
  /x

  NOT_NEEDED = /
    \bnao\ (?:vou|vamos|irei|iremos|vai)\ mais\ precisar\b|
    \bnao\ (?:vou|vamos|irei|iremos)\ precisar\ mais\b|
    \bnao\ (?:vou|vamos|irei|iremos)\ (?:acabar\ )?precisando\ mais\b|
    \bnao\ (?:preciso|precisamos|precisa|precisarei|precisaremos|precisara)\ mais\b|
    \bnao\ (?:e|eh|sera|vai\ ser)\ mais\ (?:necessari[oa]|preciso)\b|
    \bnao\ (?:ha|tem|existe)\ mais\ necessidade\b|
    \bnao\ (?:vou|vamos|irei|iremos)\ precisar\b(?!\ (?:de|do|da|dos|das|que|pra|para|montar|desmontar|incluir|levar|trazer|
                                                      embalar|carregar|descarregar|ajudante|montagem|ajuda|nada|disso))|
    \bnao\ (?:precisarei|precisaremos)\b(?!\ (?:de|do|da|dos|das|que|pra|para|incluir|levar|nada|disso))|
    \bnao\ (?:vou|vamos|irei|iremos)\ mais\ (?:fazer|viajar|mudar|me\ mudar|realizar)\b|
    \b(?:a\ )?(?:mudanca|viagem)\ (?:foi\ )?cancelad[ao]\b|\bcancelamos\ a\ (?:mudanca|viagem|compra)\b|
    \bnao\ vai\ ser\ mais\ necessari[oa]\b|
    # "Vamos vender os móveis ao invés de fazer a mudança": the move itself is off.
    \b(?:ao\ inves|em\ vez)\ d[eo]\ (?:fazer\ (?:a\ )?)?(?:mudanca|frete|transporte|mudar)\b|
    \b(?:vou|vamos|decidi|decidimos|resolvi|resolvemos)\ vender\ tudo\b
  /x

  GAVE_UP = /\b(?:desisti|desistimos|desistindo|desistiu|desistencia)\b|\b(?:vou|vamos|resolvi|resolvemos)\ desistir\b/

  # "Resolvemos ficar por aqui mesmo", "decidimos não mudar mais". Waiting at
  # home ("vou ficar aqui esperando") and keeping the date are something else.
  STAYING = /
    \b(?:resolv(?:i|emos|eu)|decid(?:i|imos|iu)|optei|optamos|vou|vamos)\ (?:por\ )?(?:ficar|permanecer|continuar)\ (?:morando\ )?
      (?:(?:por\ )?aqui\ mesmo|onde\ (?:estou|estamos|moro|moramos)|
         n[ao]\ (?:mesm[ao]\ )?(?:casa|apartamento|apto|ap|imovel)\ (?:onde|em\ que|atual|mesmo))\b|
    \b(?:resolv(?:i|emos|eu)|decid(?:i|imos|iu))\ (?:que\ )?nao\ (?:vou\ |vamos\ |iremos\ )?(?:mais\ )?(?:me\ |nos\ )?
      (?:mudar|viajar)\b(?!\ (?:a|as|o|os|de|do|da|para|pra)\b)
  /x

  # "Desisti de levar o rack", "desistimos de levar o filtro": an item.
  GAVE_UP_ITEM = /\bdesist\w*\ (?:de|do|da|dos|das)\ (?!(?:fazer|a\ mudanca|mudanca|mudar|me\ mudar|viagem|frete|orcamento|
                                                         transporte|servico|contratar|cotacao)\b|
                                                         levar\b(?!\ (?:o|a|os|as|um|uma|meu|minha|esse|essa)\b))/x

  REFUSED = /
    \bnao\ (?:tenho|temos)\ (?:mais\ )?interesse\b|\bsem\ interesse\b|\bperdi\ o\ interesse\b|
    \bnao\ (?:quero|queremos)\ mais\b|
    \bnao\ (?:vou|vamos|irei|iremos)\ (?:mais\ )?(?:querer|fechar|contratar|seguir|prosseguir|continuar|
                                                  fazer\ (?:a\ mudanca|o\ frete|o\ orcamento)|
                                                  dar\ (?:prosseguimento|seguimento|continuidade|sequencia))\b|
    \bnao\ (?:quero|queremos)\ (?:fechar|contratar|seguir|prosseguir|o\ servico|seu\ servico|o\ frete|a\ mudanca|o\ orcamento)\b|
    \bnao\ irei\ contratar\b|
    \bpode(?:mos)?\ (?:estar\ )?(?:cancelar|cancelando|desconsiderar|desconsiderando|encerrar|encerrando)\b|
    \b(?:cancela|cancele|cancelar|cancelem)\ (?:o|a|essa|esse|minha|meu)\ (?:frete|cotacao|orcamento|mudanca|pedido|servico|solicitacao)\b|
    \bdesconsider\w*\ (?:o\ |a\ |meu\ |minha\ |sua\ |essa\ |esse\ )?(?:orcamento|cotacao|pedido|solicitacao|mudanca|frete|empresa)\b|
    \A(?:pode\ |por\ favor\ |favor\ )?desconsider\w*[\s,.!]*(?:obrigad\w*[\s,.!]*)?\z|
    \bdeixa\ (?:pra|para)\ la\b|\bdeixa\ quieto\b|
    \b(?:vou|vamos)\ (?:procurar|buscar)\ outra\ (?:empresa|transportadora)\b|
    \bmelhor\ nao\b|
    \bnao\ (?:vou|vamos)\ (?:mais\ )?fazer\b[\s,.!]*(?:\z|obrigad|agora\b|por\ enquanto)|
    \A(?:(?:bom\ dia|boa\ tarde|boa\ noite|oi+|ola)[\s,.!]*)?(?:infelizmente\ )?nao\ deu\ (?:certo|negocio)[\s,.!]*(?:obrigad\w*[\s,.!]*)?\z|
    \bnao\ quero\ (?:mais\ )?(?:saber|fazer\ (?:a\ )?cotacao)\b
  /x

  # The value does not work for the client, or a goodbye that only follows a
  # refusal: "Obrigada. Mas por esse valor não dá", "Esse valor de 2,100 não",
  # "Infelizmente não faremos o frete", "Mesmo assim obrigada pela atenção".
  PRICE_REFUSAL = /
    \b(?:por|com|nesse|neste|desse|deste|pra|para)\ (?:ess[ea]|est[ea]|o|um|tal|ess[ea]s)?\s?(?:valor|preco)\b[^.!?]{0,20}?
      \bnao\ (?:da|rola|consigo|conseguimos|fecho|fechamos|compensa|vai\ dar|tem\ como|cabe|posso|podemos|fica\ viavel)\b|
    \b(?:ess[ea]|est[ea]|o|seu)\ (?:valor|preco|orcamento)\b[^.!?]{0,20}?\bnao\ (?:da|rola|cabe|compensa|consigo|fecho|vai\ dar)\b|
    \A(?:(?:obrigad[oa]|obg|ok)[\s,.!]*)?(?:mas\ )?(?:ess[ea]|est[ea]|o)\ (?:valor|preco)\b[^.!?]{0,25}\bnao[\s,.!]*\z|
    \bnao\ (?:faremos|farei|fecharemos|fecharei|contrataremos|contratarei)\b|
    \bnao\ (?:vou|vamos|iremos|irei)\ conseguir\ (?:fechar|fazer\ (?:o\ frete|a\ mudanca)|pagar)\b|
    \bmesmo\ assim\ (?:muito\ )?(?:obrigad\w*|agradec\w*|obg)\b|
    \bfica\ (?:pra|para)\ (?:a\ |uma\ )?(?:proxima|outra\ oportunidade|outra\ vez)\b|
    \bnao\ da\ (?:pra|para)\ (?:fechar|seguir|pagar\ (?:esse|este|isso|tudo\ isso))\b
  /x

  # A company message that answered the negotiation: the discount card, the
  # "best value", a value kept after a counteroffer. After it, a refusal of the
  # value has no reajuste left.
  # "Valor final" alone is not here: 99 of 100 real messages with it were the
  # assistant saying that the sector would calculate the "valor final".
  FINAL_OFFER = /
    \bdesconto\ aplicado\b|\bconsegui(?:mos)?\ melhorar\b|\bmelhor\ valor\ que\ (?:consegui(?:mos)?|consigo|podemos|posso)\b|\bvoce\ economiza\b|
    \bo\ maximo\ que\ (?:consegui(?:mos)?|consigo|podemos|posso)\b|\bnosso\ (?:limite|minimo|ultimo\ valor)\b|\bultimo\ valor\b|
    \bnao\ (?:conseguimos|consigo|podemos)\ (?:baixar|reduzir|chegar|fazer\ por|(?:dar|aplicar)\ (?:mais\ )?desconto)\b|
    \bsem\ desconto\b
  /x

  # The discount was refused: "valor mantido". A recalculation says it too, but
  # there it only means that the new list costs the same.
  VALUE_HELD = /\b(?:mantivemos|manteremos|mantive|mantenho)\ o\ (?:mesmo\ )?valor\b|\bvalor\ (?:foi\ )?mantido\b|
                \bnao\ (?:deu|da)\ (?:para|pra)\ baixar\b/x
  RECALCULATED = /\bo\ que\ mudou\b|\ba\ carga\ segue\b/

  # The whole message is only a "no": "Não quero", "Não vou querer, obrigada".
  PLAIN_REFUSAL = /\A(?:(?:bom\ dia|boa\ tarde|boa\ noite|oi+|ola|obrigad[oa]|obg|sim|nao)[\s,.!]*)*
                   (?:eu\ |nos\ |mas\ |mais\ |entao\ )?nao,?\ (?:quero|queremos|vou\ querer|vamos\ querer|irei\ querer)
                   (?:\ mais)?(?:\ nao)?(?:\ agora)?(?:\ seu\ servico)?
                   [\s,.!]*(?:(?:obrigad[oa]|obg|valeu|vlw|agradeco|muito\ obrigad[oa])[\s,.!]*)*\z/x

  STOP = /
    \bpode\ (?:tirar|remover|excluir|apagar)\ (?:o\ )?meu\ (?:numero|contato|telefone)\b|
    \b(?:pare|parem|para)\ de\ (?:me\ )?(?:mandar|enviar|chamar|incomodar)\b|
    \bnao\ (?:me\ )?(?:mande|mandem|envie|enviem|chame|chamem)\ mais\b|
    \bnao\ quero\ (?:mais\ )?(?:receber|mensage\w*)\b|
    \b(?:pode\ )?encerrar\ (?:os\ )?(?:lembretes|mensagens)\b|
    \bremov\w*\ (?:da\ lista|meu\ (?:numero|contato))\b|
    \b(?:tire|tirem|tira|retirem?|excluam?|apaguem?)\ (?:o\ )?meu\ (?:numero|contato|telefone)\b|
    \bme\ (?:tire|tirem|tira|retirem?|removam?)\ d(?:a|essa)\ lista\b
  /x

  # "Bom dia! Tudo bem? Não vamos mais precisar": a greeting, not a question.
  GREETING_QUESTION = /\b(?:tudo|td|tdo)\s+(?:bem|bom|certo|joia)\s*\?+|\bcomo\s+(?:vai|vao|voc[eê]\s+est[aá]|vc\s+t[aá]|est[aã]o)\s*\?+/i

  PRICE = /\b(?:car[oa]|carissim\w*|salgad[oa]|valor|preco|orcamento\ (?:ficou|esta|ta)|fora\ do|acima\ do|nao\ cabe|bolso|condic\w*)\b/

  # Services and items of the quote: "não vou precisar de ajudante".
  QUOTE_ITEM = /\b(?:ajudant\w*|montag\w*|desmont\w*|montad\w*|montar|embal\w*|segur[oa]|carga|descarg\w*|carreg\w*|caix\w*|
                    sofa|geladeir\w*|armari\w*|guarda[\s-]roupa\w*|cama|rack|mesa|moto|fogao|colch\w*|maquina|tv|bau|itens|item|
                    elevador|escada|andar|parcel\w*|pix|sinal)\b/x
  ELSEWHERE = /\b(?:outr[ao]s?|empresa|transportadora|prestador|transportador|frete|carreto|opcao|transporte|mudanca)\b/

  DENIAL = /
    \b(?:nao|no|nem)\ (?:vou|vamos|iremos|irei|quero|queremos)\ (?:desistir|cancelar)\b|\bdesistir\ nao\b|
    \bnao\ cancel\w*|\bsem\ cancelar\b|\bainda\ nao\ (?:fechei|fechamos|contratei|contratamos|decidi|decidimos|me\ mudei)\b|
    \bnao\ (?:fechei|fechamos|contratei)\ com\ ninguem\b|\bnao\ fechamos\ ainda\b|
    \bquem\ sabe\b|\bainda\ (?:estou|to|estamos|tou)\ (?:vendo|pesquisando|cotando|decidindo|avaliando)\b|
    \bespero\ que\ (?:ainda\ )?nao\b|\bquase\ desist\w*|\b(?:fechar|contratar|decidir)\ ainda\b|
    \bnao\ (?:consegui|conseguimos|encontrei|encontramos|achei|arrumei)\b|\btalvez\b|\bnao\ estou\ descartando\b|
    \bquero\ (?:fazer|ver|receber)\ (?:primeiro\ )?(?:um\ |o\ )?orcamento\b
  /x

  # "Desisti, vamos aguardar mais um pouco", "mais pra frente eu chamo": later, not never.
  DEFERRAL = /
    \b(?:aguard|esper)\w*\ (?:mais\ )?(?:um\ pouco|uns\ dias|um\ tempo|mais\ um\ pouco)\b|\bmais\ (?:pra|para)\ frente\b|
    \b(?:adiar|adiamos|adiei|adiou|adiada|adiado|remarcar)\b|\bano\ que\ vem\b|\bproximo\ (?:mes|ano)\b|
    \b(?:depois|futuramente|quando\ (?:tiver|for|precisar|decidir))\ (?:eu\ |a\ gente\ )?(?:volto|retorno|chamo|aviso|falo|entro)\b
  /x

  # "Se vocês cancelarem...", "se não fechar com eles volto", "caso der certo".
  CONDITION = /\b(?:se|caso|senao)\ (?:nao\ )?(?:voces|vcs|vc|voce|cancel\w*|der|derem|conseguir\w*|fizer\w*|fecharem|fechar|
                                              baixar\w*|fazer\w*|o\ valor|ficar|for|tiver|puder\w*|melhorar\w*|cobrir\w*)\b|\bsem\ (?:saber|ter\ certeza)\b/x

  # A positive close with the company: "meu esposo já fechou com vocês".
  CLOSED_WITH_US = /\b(?:fech\w*|contrat\w*|seguir|seguimos|ficar|ficamos)\ (?:tudo\ )?com\ (?:voces|vcs|vc|voce|a\ rotta|rotta|o\ senhor|a\ senhora)\b/
  NEGATION_NEAR = /\bnao\b[^.!,;]{0,25}\z/

  # Who already hired somebody says goodbye with "futuramente chamo vocês" or
  # "quem sabe na próxima": that is courtesy, not a move put off.
  HIRED = /(?<!nao\ )(?<!se\ )\b(?:fechei|fechamos|contratei|contratamos)\ (?:a\ mudanca\ |o\ frete\ |o\ transporte\ )?com\ #{OTHERS}/x

  Result = Struct.new(:kind, :pattern, :text, keyword_init: true) do
    def candidate?
      kind.present?
    end
  end

  def self.call(content)
    new(content).call
  end

  # Worth the AI's reading, even when no pattern recognises a refusal.
  def self.possible?(content)
    text = Rotta::AutomaticLabels::CaioRules.normalize(content)
    text.length.between?(2, MAX_POSSIBLE_CHARS) && text.match?(POSSIBLE) &&
      !text.match?(Rotta::AutomaticLabels::CaioRules::AUTO_REPLY)
  end

  def self.final_offer?(content)
    text = Rotta::AutomaticLabels::CaioRules.normalize(content)
    text.match?(FINAL_OFFER) || (text.match?(VALUE_HELD) && !text.match?(RECALCULATED))
  end

  def initialize(content)
    @text = Rotta::AutomaticLabels::CaioRules.normalize(content)
    @raw = Rotta::AutomaticLabels::CaioRules.clean(content)
  end

  def call
    reason = blocked
    return Result.new(text: @text, kind: nil, pattern: reason) if reason

    kind, pattern = detected
    return Result.new(text: @text, kind: nil, pattern: nil) unless kind
    return Result.new(text: @text, kind: nil, pattern: 'item_do_orcamento') if about_an_item?(kind)

    kind = 'preco' if %w[sem_interesse nao_precisa_mais].include?(kind) && @text.match?(PRICE)
    Result.new(text: @text, kind: kind, pattern: pattern)
  end

  private

  def detected
    return %w[pediu_para_parar stop] if @text.match?(STOP)
    return %w[fechou_com_outra closed_elsewhere] if @text.match?(CLOSED_ELSEWHERE)
    return %w[nao_precisa_mais not_needed] if @text.match?(NOT_NEEDED)
    return %w[desistiu gave_up] if @text.match?(GAVE_UP) && !@text.match?(GAVE_UP_ITEM)
    return %w[desistiu staying] if @text.match?(STAYING)
    return %w[sem_interesse plain_refusal] if @text.match?(PLAIN_REFUSAL)
    return %w[sem_interesse refused] if @text.match?(REFUSED)
    return %w[preco price_refusal] if @text.match?(PRICE_REFUSAL)

    nil
  end

  def blocked
    return 'vazia' unless @text.match?(/[a-z]/)
    return 'longa' if @text.length > MAX_CHARS
    return 'pergunta' if @raw.gsub(GREETING_QUESTION, ' ').include?('?')
    return 'automatica' if @text.match?(Rotta::AutomaticLabels::CaioRules::AUTO_REPLY)
    # "Por esse valor não conseguimos" reads as a denial ("não conseguimos").
    hired = @text.match?(HIRED)
    denial = (hired ? @text.gsub(/\bquem sabe\b/, ' ') : @text).match?(DENIAL)
    return 'negacao' if denial && !@text.match?(PRICE_REFUSAL)
    return 'condicao' if @text.match?(CONDITION)
    return 'adiamento' if @text.match?(DEFERRAL) && !hired
    return 'fechou_com_a_empresa' if closed_with_us?

    nil
  end

  # A refusal is about an item when it names a service or item of the quote:
  # "não vou precisar de ajudante", "já contratamos desmontador". Closing
  # with another company stays a refusal when it names one ("fechei com uma
  # transportadora com ajudantes"); a request to stop always does.
  def about_an_item?(kind)
    return false if kind == 'pediu_para_parar' || !@text.match?(QUOTE_ITEM)

    kind != 'fechou_com_outra' || !@text.match?(ELSEWHERE)
  end

  def closed_with_us?
    position = 0
    while (found = CLOSED_WITH_US.match(@text, position))
      return true unless @text[0...found.begin(0)].match?(NEGATION_NEAR)

      position = found.end(0)
    end
    false
  end
end
