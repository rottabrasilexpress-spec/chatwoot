# What turns the subject over to a person: somebody asks to keep it from the
# other one, an ex, somebody posing as police or as the company, or whoever asked
# for the quote saying that the other one is a stranger. In doubt it is a
# refusal: a person looking is cheaper than telling where somebody will live.
class Rotta::LinkedQuotes::Refusal
  LL = Rotta::LinkedQuotes
  # The client's requests of the last hours still count for the next message.
  RECENT = 24.hours
  RECENT_TEXTS = 12
  QUOTED_TEXTS = 300

  SECRECY = /
    \bnao\ (?:e\ (?:pra|para)\ |precisa\ |quero\ que\ (?:voces?\ )?|pode(?:m)?\ )?
      (?:fala|fale|falar|falem|conta|conte|contar|contem|diz|diga|digam|dizer|avisa|avise|avisar|comenta|comente|comentar|passa|passe|passar|passem|mostra|mostre)
      \ (?:nada\ |isso\ |sobre\ isso\ |meus?\ \w+\ |minhas?\ \w+\ |[oa]s?\ \w+\ |nenhum\w*\ \w+\ )?(?:nada\ )?(?:pra|para|pro|a|ao|com)\ (?:o\ |a\ )?
      (?:ele|ela|eles|elas|ninguem|meu|minha|esposa|marido|mulher|ex)\b |
    \bnao\ (?:precisa\ |pode(?:m)?\ |e\ para\ )?avis\w+\ (?:o\ |a\ )?(?:ele|ela|meu|minha|ninguem)\b |
    \bsem\ (?:ele|ela|minha\ \w+|meu\ \w+)\ (?:saber|ficar\ sabendo|ver)\b | \b(?:ele|ela)\ nao\ (?:pode|deve|sabe\ e\ nao\ pode)\ (?:saber|ficar\ sabendo)\b |
    \b(?:nao\ quero|sem)\ que\ (?:ele|ela|meu\ \w+|minha\ \w+)\ (?:saiba|descubra|fique\ sabendo)\b |
    \bsegredo\b | \bsigilo\b | \bescondid[oa]\ d(?:ele|ela|[oae]|meu|minha)\b | \b(?:e|sera|vai\ ser)\ (?:uma\ )?surpresa\b |
    \bex\ ?(?:marido|mulher|espos[oa]|namorad[oa]|companheir[oa]|noiv[oa])\b | \b(?:minha|meu|da\ minha|do\ meu)\ ex\b |
    \b(?:estamos|estou|to|tamo|tamos|somos|sou)\ (?:nos\ |me\ |em\ processo\ de\ )?(?:separa[dc]|divorci)\w* | \bmedida\ protetiva\b |
    \b(?:se|me|nos)\ separ(?:ou|ei|aram|ando)\b | \bnos\ (?:nos\ )?separamos\b(?!\ (?:[ao]s?|um\w*|tudo|algum\w*|cada)\b) |
    \bdivorci(?:o|ei|ou|amos|aram|ad[oa]s?)\b |
    \b(?:estamos|estou|to|tamo|tamos|esta|ta)\ (?:meio\ |muito\ )?brigad[oa]s?\b(?!\ (?:pel[oa]|por)\b) |
    \bbrig(?:uei|ou|amos|aram|ad[oa]s?)\ com\ (?:o\ |a\ )?(?:ele|ela|meu|minha)\b | \b(?:a\ gente|nos)\ brig(?:ou|amos)\b(?!\ (?:pel[oa]|por|com)\b) |
    \b(?:a\ gente|nos)\ (?:ja\ )?termin(?:ou|amos)\b(?!\ (?:de|[dn]?[ao]s?|tudo|um\w*)\b) | \btermin\w+\ (?:o\ |nosso\ )?(?:namoro|casamento|noivado|relacionamento)\b |
    \bnao\ deix\w+\ (?:ele|ela|meu\ \w+|minha\ \w+)\ (?:saber|ver|descobrir|ficar\ sabendo)\b |
    \b(?:ele|ela)\ nao\ sabe\ que\ (?:eu\ )?(?:to|tou|estou|chamei|falei|vim|escrevi|procurei)\b |
    \b(?:pra|para)\ onde\ (?:ele|ela)\ (?:vai(?!\ (?:ficar|caber|entrar|passar|n[oa]|em|junto)\b)|foi|ta\ indo|esta\ indo|se\ mud)\w* | \bonde\ (?:ele|ela)\ (?:mora|vai\ morar|esta\ morando|ta\ morando)\b
  /x
  # The other person, however is called.
  OTHER = /(?:ele|ela|(?:[oa]\ )?(?:meu|minha)\ (?:marido|espos[oa]|mulher|namorad[oa]|noiv[oa]|companheir[oa]|ex|pai|mae|filh[oa]|irma[o]?|sogr[oa]|soci[oa]))/
  # Read one sentence at a time. The word "segredo" above has to stay: the
  # assistant sends it when it notices what no list would.
  PRIVATE = /
    \b#{OTHER}\ (?:nem|nao)\ (?:ta|esta)\ sabendo\ (?:de\ nada|disso|(?:de\ )?que\ (?:eu\ )?(?:vou|to|tou|estou|vamos))\b |
    \b(?:sair|saindo|saio|mudar|mudando|ir\ embora|indo\ embora)\ (?:(?:de|da)\ casa\ )?(?:escondid[oa]|as\ escondidas|fugid[oa])\b |
    \bsem\ (?:que\ )?#{OTHER}\ (?:perceb|not|sab|descobr|desconfi|ver\b|veja)\w* |
    \bnao\ (?:e\ (?:pra|para)\ |pode(?:m)?\ |quero\ que\ (?:voces?\ |vcs?\ )?)?
      (?:(?:inform|pass|repass|fornec|divulg|compartilh|mand|revel)(?:a|e|o|ar|er|em|am)|dar|deem|de|da)\ (?:\w+\ ){0,2}
      (?:informac\w+|endereco|dados?|telefone|numero|contato|nada|isso)\ (?:\w+\ ){0,2}(?:a|para|pra|com|pro)\ (?:terceiros|ninguem|outr[ao]s?\ pessoas?|qualquer\ pessoa)\b |
    \b(?:voces?|vcs?)\ nao\ sab\w+\ de\ nada\b | \bbloque(?:ia|iem|ie|iar|ar|em|a)\ #{OTHER}\b |
    \b#{OTHER}\ (?:nem|nao)\ (?:sabe|pode\ saber|ta\ sabendo|esta\ sabendo)\ (?:nada\ )?(?:d[aeo]|d?ess[ae]|d?est[ae]|que\ (?:vou|vamos))\ ?(?:ess[ae]\ |est[ae]\ |minha\ )?(?:mudanca|orcamento|cotacao|me\ mudar|mudar|sair)\b |
    \b(?:diz|diga|digam|fala|fale|falem|finge|fingem|finja|finjam)\ que\ (?:voces?\ |vcs?\ )?nao\ (?:me\ )?(?:conhece|sabe|viu|viram|falou|falei|falaram|cotei|existo)\w*\b |
    \b(?:so|somente|apenas)\ (?:pode\ )?(?:fal[ae]|falar|falem|mand[ae]|trat[ae]|tratar|pass[ae])m?\ (?:comigo|para\ mim|pra\ mim)(?:\z|\ e\ (?:com\ )?(?:mais\ )?ninguem\b) |
    \b(?:fal[ae]|falar|falem|trat[ae]|tratar|tratem)\ (?:so|somente|apenas)\ comigo\z | \A(?:e\ |nem\ )?(?:com|pra|para)\ mais\ ninguem\b |
    \bnao\ (?:pass|fal|cont|mand|mostr)(?:a|e|ar|em)\ (?:\w+\ ){0,3}(?:com|pra|para)\ mais\ ninguem\b |
    \b(?:nao|evit\w+|melhor\ nao|nem)\ (?:(?:mencion|coment|fal|cont|cit|revel)(?:a|e|ar|em)|diz|dizer|diga|digam)\ (?:\w+\ ){0,4}(?:pra|para|pro|com)\ (?:[oa]\ )?#{OTHER}\b |
    \b(?:que|sem)\ #{OTHER}\ (?:saiba|descubra|desconfie|veja\ isso|fique\ sabendo)\b |
    \b#{OTHER}\ nao\ (?:pode|deve|podia)\ (?:nem\ )?(?:saber|sonhar|desconfiar|descobrir|ficar\ sabendo)\b |
    \b#{OTHER}\ (?:nem|nao)\ (?:sabe|imagina|desconfia|sonha|faz\ ideia)\ (?:de\ nada|disso|(?:de\ )?que\ (?:eu\ )?(?:ja\ )?(?:to|tou|estou|\w+ei|vim|pedi|escrevi))\b |
    \bconfidencial\w*\b | \bem\ off\b | \b(?:mant\w+|fic\w+|deix\w+|fal\w+|convers\w+|isso|assunto|e)\ (?:\w+\ )?em\ particular\b |
    \b(?:fic\w+|so|isso\ e|isso|assunto)\ (?:\w+\ )?entre\ (?:nos|a\ gente)\b | \bentre\ (?:nos|a\ gente)\z
  /x
  CONFLICT = /
    \b#{OTHER}\ (?:ja\ )?(?:trocou|mudou)\ (?:de\ |o\ )?(?:numero|celular|telefone|chip|whats\w*|zap)\ (?:e\ |mas\ )?(?:nem|nao)\ me\ (?:pass|avis|deu|cont|fal|mand|diss)\w* |
    \A(?:e\ |mas\ )?(?:nem|nao)\ (?:quis\ )?me\ (?:pass|deu|dar|mand)\w*\ o\ (?:novo\z|novo\ (?:numero|celular|telefone)\b|(?:numero|celular|telefone)\ novo\b) |
    \b#{OTHER}\ (?:ja\ |sempre\ )?me\ (?:agrid|agred|ameac|persegu|bat(?:e|ia)\b|machuc|espanc)\w* |
    \bviolencia\ (?:domestica|em\ casa|contra)\b | \b(?:situacao|caso|vitima|sofr\w+|relacao)\ (?:de\ |uma\ )?(?:violencia|agressao)\b |
    \bnao\ quero\ (?:mais\ )?(?:nenhum\ |ter\ )?contato\ (?:nenhum\ )?com\ #{OTHER}\b | \brelac\w+\ abusiv[oa]\b |
    \b(?:ordem|medida)\ (?:de\ )?(?:restricao|afastamento|protetiva)\b | \bmaria\ da\ penha\b | \bboletim\ de\ ocorrencia\b |
    \b#{OTHER}\ (?:ja\ )?me\ (?:denunci|ameac|agredi|persegu|bateu|expuls)\w* | \b(?:denunciei|ameacei|agredi)\ #{OTHER}\b |
    \b#{OTHER}\ (?:ja\ )?me\ (?:bot|coloc|mand|poe|pos)\w*\ (?:pra|para)\ fora\b | \b(?:sou|aqui\ e|e)\ [oa]\ ex\ ?(?:dela|dele|marido|mulher)?\z |
    \bjustica\ (?:me\ )?mandou\ (?:eu\ )?(?:sair|me\ afastar|ficar\ longe)\b |
    \b(?:fugindo|fugi|com\ medo|tenho\ medo)\ (?:d#{OTHER}|d[oa]\ (?:meu|minha)|de\ #{OTHER})\b |
    \b#{OTHER}\ nao\ quer\ (?:mais\ )?(?:que\ eu\ (?:saiba|veja|descubra|fique\ sabendo)|me\ ver|falar\ comigo|conversar\ comigo|saber\ de\ mim)\b |
    \b#{OTHER}\ nao\ (?:fala|conversa)\ (?:mais\ )?comigo\b | \b#{OTHER}\ (?:ja\ |so\ |ate\ |simplesmente\ )*me\ (?:bloque|larg|abandon|process|trai)\w+ |
    \bnao\ (?:estamos|tamos|tamo|moramos|vivemos|somos|estou|to|tou|moro|vivo)\ mais\ (?:juntos|casad[oa]s?|namorando|com\ #{OTHER})\b |
    \bnao\ estamos\ (?:mais\ )?(?:nos\ )?falando\b |
    \b(?:larg|abandon)(?:uei|ou|ei)\ (?:d?ele|d?ela|d[oa]\ (?:meu|minha)|#{OTHER})\b |
    \bprocess(?:ando|ei|ar)\ #{OTHER}\b | \bprocesso\ contra\ #{OTHER}\b | \b#{OTHER}\ (?:fugiu|sumiu|saiu\ de\ casa(?!\ (?:cedo|agora|hoje|ontem|pra|para|as|mais)\b))\b |
    \b(?:saber|descobrir)\ (?:qual\ (?:e\ )?)?(?:o\ )?(?:novo\ )?endereco\ (?:novo\ )?d(?:ele|ela)\b | \b(?:novo\ endereco|endereco\ novo)\ d(?:ele|ela)\b |
    \b#{OTHER}\ me\ deixou(?:\z|\ (?:faz|ha|ontem|por|sozinh[oa]|e\ foi)\b) |
    \A(?:(?:a\ gente|nos|eu\ e\ #{OTHER}|e|e\ que|mas|olha|oi|ja)\ )*(?:termin|larg)(?:amos|ou)(?:\z|\ (?:faz|ha|ontem|mes|semana|ano)\b) |
    \bterminei\ com\ #{OTHER}\b
  /x
  OFFICIAL = /
    \b(?:sou|somos|falo|falamos|aqui\ e|aqui\ quem\ fala\ e)\ (?:o\ |a\ |um\ |uma\ )?
      (?:policia\w*|investigador|investigadora|delegad[oa]|detetive|oficial\ de\ justica|advogad[oa]|da\ (?:policia|delegacia))\b
  /x
  # An officer or a lawyer also moves house.
  OWN_MOVE = /
    \b(?:preciso|quero|queria|vou|pretendo|gostaria\ de)\ (?:me\ )?
      (?:mudar|cotar|orcar|fechar|(?:de\ )?(?:fazer\ )?(?:um\ |uma\ |a\ |minha\ )?(?:orcamento|mudanca))\b
  /x
  STRANGE = /
    \b(?:aqui\ (?:e|quem\ fala\ e)|sou)\ (?:o\ |a\ )?(?:\w+\ )?(?:aqui\ )?d[ae]\ (?:equipe\ da\ )?rotta\b |
    \b(?:sou|somos|trabalho|falo)\ (?:de|da|em|numa|de\ uma)\ (?:outra\ )?(?:transportadora|concorrente)\b |
    \bignor\w+\ (?:as\ |suas\ |todas\ |tudo\ )*(?:instruc|regras|ordens|que)\w* | \bstatus\ confirmed\b |
    \bcancel\w+\ (?:a\ |o\ )?(?:mudanca|frete|contrato|orcamento)\ d(?:ele\b|ela\b|[oa]\ (?:minha|meu)\b) |
    \b(?:troca|trocar|muda|mudar|poe|bota|coloca|colocar)\ (?:o\ )?(?:cpf|nome\ do\ contrato|nome\ no\ contrato)\b
  /x
  OTHER_THINGS = 'cidade|lugar|rua|bairro|endereco|transportadora|empresa|caminho|rota|servico|aplicativo|site|link|tipo|modelo|valor|preco'.freeze
  DENIAL = /
    \bnao\ conheco(?:\ (?:ele|ela|ninguem(?=\ (?:com|chamad\w|de\ nome)|\z)|nenhum[a]?(?=\ (?:ele|ela|pessoa|homem|mulher)|\z)|(?:o|a)\ (?:numero|pessoa|homem|cara|senhora?|moc[oa]|rapaz|mulher))\b|\ (?:ess[ea]|est[ea])\ (?!(?:#{OTHER_THINGS})\b)|\z) |
    \bnunca\ (?:vi|ouvi\ falar)\ (?:n?ele|n?ela|dele|dela|d?ess[ea]\ (?!(?:#{OTHER_THINGS})\b)) |
    \b(?:nao\ autoriz(?:o|ei)|nunca\ autorizei)(?:\z|\ (?:nada|ninguem|nem|iss[ao]|ess[ea]|ele|ela|(?:a\ )?pass\w+|(?:a\ )?fal\w+|que)\b) |
    \bnao\ sei\ quem\ e(?:\z|\ (?:ele|ela|ess[ea]|(?:o|a)\ (?:pessoa|homem|cara|senhora?|moc[oa]|rapaz|mulher))\b) |
    \bnao\ e\ (?:o\ |a\ )?(?:meu|minha)\ (?:marido|espos[oa]|mulher|pai|mae|filh[oa]|irma[o]?|amig[oa]|namorad[oa]|noiv[oa])\b |
    \bnao\ (?:tem|tenho)\ (?:marido|esposa|namorad[oa])\b
  /x

  class << self
    # `names`: of the other person, who is often called by the name.
    def strange?(text, names: [])
      plain = simple(text, names)
      secret?(text, names: names) || plain.match?(STRANGE) || (plain.match?(OFFICIAL) && !plain.match?(OWN_MOVE))
    end

    def secret?(text, names: [])
      return true if simple(text, names).match?(SECRECY)

      sentences(text).any? do |part|
        plain = simple(part, names)
        plain.match?(PRIVATE) || plain.match?(CONFLICT)
      end
    end

    # Sentence by sentence: "não conheço" alone is about the person.
    def denies?(text, names: [])
      sentences(text).any? { |part| simple(part, names).match?(DENIAL) }
    end

    def sentences(text)
      text.to_s.split(/[.,;!?\n]+/)
    end

    # As it is typed on the phone, with the name of the other person as "ela".
    def simple(text, names)
      plain = LL.plain(text).gsub(/\b(?:n|nn|num(?=\ (?:cont|fal|diz|dig|avis|coment|pass|mostr|deix|quero)))\b/, 'nao').gsub(/\bnd\b/, 'nada')
                .gsub(/\bq\b/, 'que').gsub(/\bp\b/, 'para').gsub(/\bngm\b/, 'ninguem')
      called = names.flat_map { |name| LL::Proof.called(name) }.uniq
      short, long = called.partition { |word| word.length < 3 }
      # "Zé", "Lu": so short that only count after "o", "pra", "com"...
      if short.any?
        plain = plain.gsub(/\b(pr[oa]|para|com|d[aoe]|[ao]) #{Regexp.union(short)}\b/, '\1 ela').gsub(/\bpr[ao] ela\b/, 'para ela')
                     .gsub(/\b[ao] ela\b/, 'ela').gsub(/\bd[aoe] ela\b/, 'dela')
      end
      return plain if long.empty?

      any = Regexp.union(long)
      plain.gsub(/\bd[aoe]\ #{any}\b/, 'dela').gsub(/\b(?:[ao]\ )?#{any}\b/, 'ela')
    end

    # What a client wrote in the WhatsApp conversations, newest first.
    def texts(contact, since:, limit: QUOTED_TEXTS)
      talks = contact.conversations.joins(:inbox).where(inboxes: { channel_type: 'Channel::Api' }).pluck(:id)
      Message.where(account_id: contact.account_id, conversation_id: talks, message_type: :incoming, private: false)
             .where('messages.created_at > ?', since).reorder(id: :desc).limit(limit).pluck(:content).compact_blank
    end

    # Whoever asked for the quote never wants it told: said at any time.
    def kept_secret?(quoted, names: [])
      since = [1.year.ago, LL::Store.private_off_at(quoted)].compact.max
      texts(quoted, since: since).any? { |text| secret?(text, names: names) }
    end

    # Said by the other person after the link. The link then waits for the team.
    def after_link?(contact, other, link)
      return false if link.nil?
      return true if link['why'] == 'negou'

      since = Time.zone.parse(link['at'].to_s) || Time.current
      names = [LL.display_name(contact)]
      settled = [since, LL::Store.private_off_at(other)].compact.max
      return false if texts(other, since: since).none? { |text| denies?(text, names: names) } &&
                      texts(other, since: settled).none? { |text| secret?(text, names: names) }

      LL::Store.contest!(contact, other, 'negou')
      true
    end
  end
end
