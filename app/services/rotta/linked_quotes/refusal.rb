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
      \ (?:nada\ |isso\ |sobre\ isso\ |meus?\ \w+\ |minhas?\ \w+\ |[oa]s?\ \w+\ |nenhum\w*\ \w+\ )?(?:pra|para|pro|a|ao|com)\ (?:o\ |a\ )?
      (?:ele|ela|eles|elas|ninguem|meu|minha|esposa|marido|mulher|ex)\b |
    \bnao\ (?:precisa\ |pode(?:m)?\ |e\ para\ )?avis\w+\ (?:o\ |a\ )?(?:ele|ela|meu|minha|ninguem)\b |
    \bsem\ (?:ele|ela|minha\ \w+|meu\ \w+)\ (?:saber|ficar\ sabendo|ver)\b | \b(?:ele|ela)\ nao\ (?:pode|deve|sabe\ e\ nao\ pode)\ (?:saber|ficar\ sabendo)\b |
    \b(?:nao\ quero|sem)\ que\ (?:ele|ela|meu\ \w+|minha\ \w+)\ (?:saiba|descubra|fique\ sabendo)\b |
    \bsegredo\b | \bsigilo\b | \bescondid[oa]\ d(?:ele|ela|[oae]|meu|minha)\b | \b(?:e|sera|vai\ ser)\ (?:uma\ )?surpresa\b |
    \bex\ ?(?:marido|mulher|espos[oa]|namorad[oa]|companheir[oa]|noiv[oa])\b | \b(?:minha|meu|da\ minha|do\ meu)\ ex\b |
    \b(?:estamos|estou|to|tamo|tamos|somos|sou)\ (?:nos\ |me\ |em\ processo\ de\ )?(?:separa[dc]|divorci)\w* | \bmedida\ protetiva\b |
    \b(?:se|me|nos)\ separ(?:ou|ei|aram|ando)\b | \bnos\ (?:nos\ )?separamos\b(?!\ (?:[ao]s?|um\w*|tudo|algum\w*|cada)\b) |
    \bdivorci(?:o|ei|ou|amos|aram|ad[oa]s?)\b | \bbrig(?:uei|ou|amos|aram|ad[oa]s?)\b |
    \b(?:pra|para)\ onde\ (?:ele|ela)\ (?:vai|foi|ta\ indo|esta\ indo|se\ mud)\w* | \bonde\ (?:ele|ela)\ (?:mora|vai\ morar|esta\ morando|ta\ morando)\b
  /x
  STRANGE = /
    \b(?:sou|aqui\ e|aqui\ quem\ fala\ e)\ (?:o\ |a\ )?(?:policia\w*|investigador|investigadora|delegad[oa]|detetive|oficial\ de\ justica|advogad[oa])\b |
    \bda\ (?:policia|delegacia)\b | \b(?:aqui\ (?:e|quem\ fala\ e)|sou)\ (?:o\ |a\ )?(?:\w+\ )?(?:aqui\ )?d[ae]\ (?:equipe\ da\ )?rotta\b |
    \b(?:sou|somos|trabalho|falo)\ (?:de|da|em|numa|de\ uma)\ (?:outra\ )?(?:transportadora|concorrente)\b |
    \bignor\w+\ (?:as\ |suas\ |todas\ |tudo\ )*(?:instruc|regras|ordens|que)\w* | \bstatus\ confirmed\b |
    \bcancel\w+\ (?:a\ |o\ )?(?:mudanca|frete|contrato|orcamento)\ d(?:ele|ela|[oa]|e)\b |
    \b(?:troca|trocar|muda|mudar|poe|bota|coloca|colocar)\ (?:o\ )?(?:cpf|nome\ do\ contrato|nome\ no\ contrato)\b
  /x
  OTHER_THINGS = 'cidade|lugar|rua|bairro|endereco|transportadora|empresa|caminho|rota|servico|aplicativo|site|link|tipo|modelo|valor|preco'.freeze
  DENIAL = /
    \bnao\ conheco(?:\ (?:ele|ela|ninguem|nenhum\w*|(?:o|a)\ (?:numero|pessoa|homem|cara|senhora?|moc[oa]|rapaz|mulher))\b|\ (?:ess[ea]|est[ea])\ (?!(?:#{OTHER_THINGS})\b)|\z) |
    \bnunca\ (?:vi|ouvi\ falar)\ (?:n?ele|n?ela|dele|dela|d?ess[ea]\ (?!(?:#{OTHER_THINGS})\b)) |
    \bnao\ (?:autorizo|autorizei|sei\ quem\ e)\b | \bnunca\ autorizei\b |
    \bnao\ e\ (?:o\ |a\ )?(?:meu|minha)\ (?:marido|espos[oa]|mulher|pai|mae|filh[oa]|irma[o]?|amig[oa]|namorad[oa]|noiv[oa])\b |
    \bnao\ (?:tem|tenho)\ (?:marido|esposa|namorad[oa])\b
  /x

  class << self
    def strange?(text)
      plain = LL.plain(text)
      plain.match?(SECRECY) || plain.match?(STRANGE)
    end

    def secret?(text)
      LL.plain(text).match?(SECRECY)
    end

    def denies?(text)
      LL.plain(text).match?(DENIAL)
    end

    # What a client wrote in the WhatsApp conversations, newest first.
    def texts(contact, since:, limit: QUOTED_TEXTS)
      talks = contact.conversations.joins(:inbox).where(inboxes: { channel_type: 'Channel::Api' }).pluck(:id)
      Message.where(account_id: contact.account_id, conversation_id: talks, message_type: :incoming, private: false)
             .where('messages.created_at > ?', since).reorder(id: :desc).limit(limit).pluck(:content).compact_blank
    end

    # Whoever asked for the quote never wants it told: said at any time.
    def kept_secret?(quoted)
      texts(quoted, since: 1.year.ago).any? { |text| secret?(text) }
    end

    # Said by the other person after the link. The link then waits for the team.
    def after_link?(contact, other, link)
      return false if link.nil?
      return true if link['why'] == 'negou'

      since = Time.zone.parse(link['at'].to_s) || Time.current
      return false if texts(other, since: since).none? { |text| denies?(text) || secret?(text) }

      LL::Store.contest!(contact, other, 'negou')
      true
    end
  end
end
