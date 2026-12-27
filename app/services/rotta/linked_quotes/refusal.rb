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
    \bentre\ (?:nos|a\ gente)\b(?!\ e\b) | \bnao\ deix\w+\ (?:ele|ela|meu\ \w+|minha\ \w+)\ (?:saber|ver|descobrir|ficar\ sabendo)\b |
    \b(?:ele|ela)\ nao\ sabe\ que\ (?:eu\ )?(?:to|tou|estou|chamei|falei|vim|escrevi|procurei)\b |
    \b(?:pra|para)\ onde\ (?:ele|ela)\ (?:vai(?!\ (?:ficar|caber|entrar|passar|n[oa]|em|junto)\b)|foi|ta\ indo|esta\ indo|se\ mud)\w* | \bonde\ (?:ele|ela)\ (?:mora|vai\ morar|esta\ morando|ta\ morando)\b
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
      plain.match?(SECRECY) || plain.match?(STRANGE) || (plain.match?(OFFICIAL) && !plain.match?(OWN_MOVE))
    end

    def secret?(text, names: [])
      simple(text, names).match?(SECRECY)
    end

    # Sentence by sentence: "não conheço" alone is about the person.
    def denies?(text, names: [])
      text.to_s.split(/[.,;!?\n]+/).any? { |part| simple(part, names).match?(DENIAL) }
    end

    # As it is typed on the phone, with the name of the other person as "ela".
    def simple(text, names)
      plain = LL.plain(text).gsub(/\b(?:n|nn|num(?=\ (?:cont|fal|diz|dig|avis|coment|pass|mostr|deix|quero)))\b/, 'nao').gsub(/\bnd\b/, 'nada')
      called = names.flat_map { |name| LL::Proof.called(name) }.uniq
      return plain if called.empty?

      any = Regexp.union(called)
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
      texts(quoted, since: 1.year.ago).any? { |text| secret?(text, names: names) }
    end

    # Said by the other person after the link. The link then waits for the team.
    def after_link?(contact, other, link)
      return false if link.nil?
      return true if link['why'] == 'negou'

      since = Time.zone.parse(link['at'].to_s) || Time.current
      names = [LL.display_name(contact)]
      return false if texts(other, since: since).none? { |text| denies?(text, names: names) || secret?(text, names: names) }

      LL::Store.contest!(contact, other, 'negou')
      true
    end
  end
end
