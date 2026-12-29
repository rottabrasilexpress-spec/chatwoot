# The move changes hands in the conversation itself, with nobody of the team
# clicking anything:
#
# - whoever asked for the quote passes the number of who goes on ("podemos
#   continuar pelo contato do meu esposo?"): the two are linked at once and,
#   when the other one does not write first, the assistant calls the number;
# - somebody forwards the quote we sent to another person ("sou o esposo da
#   Ana, é sobre o orçamento dela"): the quote itself says whose it is;
# - the number was wrong: everything goes back and the client is asked again;
# - the value came out for who asked and the other one is waiting for it.
#
# One move, one trail: the stage goes with who continues (Carry), and that person
# is always in Caio Atenção, so that Caio follows it (Kelvin, 29/12/2026).
class Rotta::LinkedQuotes::Handoff
  LL = Rotta::LinkedQuotes
  Store = LL::Store
  Refusal = LL::Refusal
  Rules = Rotta::AutomaticLabels::CaioRules
  Quotes = RottaHub::QuoteHistory

  MIN_CONFIDENCE = 0.7
  # Before the assistant answers (she waits 90 seconds), after the client's burst.
  READ_WAIT = 12.seconds
  FORWARD_WAIT = 45.seconds
  # The other person usually writes right away: then nobody has to be called.
  CALL_WAIT = 2.minutes
  VALUE_WAIT = 4.minutes
  JUST_WROTE = 10.minutes
  # The hours of the follow-up.
  HOURS = (7...21)
  MAX_NUMBERS = 2
  QUOTED_WITHIN = 90.days
  WRONG_WITHIN = 3.days
  CONTEXT_MESSAGES = 8
  NUMBER = /(?<![\d.])(?:\+?55[\s.-]*)?\(?\s*0?[1-9][1-9]\s*\)?[\s.-]*(?:9[\s.-]*)?[2-9]\d{3}[\s.-]*\d{4}(?![\d-])/
  WRONG = /\b(?:engano|numero errado|errou o numero|pessoa errada|nao (?:pedi|fiz|solicitei) (?:nada|orcamento|nenhum)|nao vou (?:me )?mudar)\b/

  class << self
    # What this message may be, only by its words. Runs on every message.
    def kind_of(message)
      return if message.private? || message.content.blank? || !Rotta::TwinConversations.whatsapp?(message.inbox)
      return ('valor' if quote?(message.content) && role?(message, LL::CAME)) if message.outgoing?
      return unless message.incoming?
      return 'encaminhado' if quote?(message.content)
      return 'engano' if role?(message, LL::QUOTED) && wrong?(message.content)

      'numero' if numbers(message.content).any?
    end

    def schedule(message)
      kind = kind_of(message)
      return unless kind

      wait = { 'encaminhado' => FORWARD_WAIT, 'valor' => VALUE_WAIT }.fetch(kind, READ_WAIT)
      Rotta::LinkedHandoffJob.set(wait: wait).perform_later(kind, message.id)
    rescue StandardError => e
      Rails.logger.warn("[rotta] vinculo: mensagem #{e.class}")
    end

    def quote?(text)
      text.to_s.include?(Quotes::TITLE)
    end

    def wrong?(text)
      plain = LL.plain(Rules.clean(text))
      plain.match?(WRONG) || Refusal.denies?(text)
    end

    # The phones written in a message, as the eleven or ten digits of Brazil.
    def numbers(text)
      clean = Rules.clean(text)
      clean.scan(NUMBER).filter_map do |found|
        digits = found.gsub(/\D/, '').sub(/\A55(?=\d{10,11}\z)/, '').sub(/\A0+/, '')
        next if digits.length == 11 && digits[2] != '9'

        digits if digits.length.between?(10, 11)
      end.uniq
    end

    def waiting(digits)
      { 'status' => 'waiting', 'number' => digits.to_s.gsub(/\D/, '').last(4) }
    end

    # The step of the call, for a road that starts again.
    def call_step(status)
      CALLED[status] || ['waiting', nil]
    end

    private

    def role?(message, role)
      Store.links(message.conversation.contact).any? { |item| item['role'] == role && item['state'] == LL::CONFIRMED }
    end
  end

  def initialize(conversation, reader: nil)
    @conversation = conversation
    @contact = conversation.contact
    @account = conversation.account
    @reader = reader || LL::Reader.new
  end

  # ---------- 1. "podemos continuar pelo contato 34 9...?"

  def passed(message)
    digits = (self.class.numbers(message.content) - [own_digits]).first
    return :nada if digits.nil? || same_phone?(digits) || closed?(@conversation)

    said = @reader.passed(last_message: Rules.clean(message.content), recent_messages: recent(message), number: digits, client: name_of(@contact))
    return :nada if said.action == 'nao' || said.confidence < MIN_CONFIDENCE
    return team('sigilo') if Store.private?(@contact) || Refusal.strange?(recent_words, names: [said.name].compact_blank)
    return team('muitos_numeros') if handed.size >= MAX_NUMBERS

    other = known(digits) || (new_person(digits, said) if said.action == 'continuar')
    return :sem_whatsapp if other.nil? && said.action == 'continuar'
    return :nada if other.nil? || other.id == @contact.id
    return team('sigilo') if Store.private?(other)
    # A client with a move of their own: the number alone never opens it. Whoever
    # came after a quote proves it in the assistant's search.
    return (LL::Moves.new(@contact, remote: false).open.any? ? team('outro_cliente', other) : :nada) if moving?(other)

    hand_over(other, said, digits, message)
  end

  # ---------- 2. somebody forwards our quote

  def forwarded(message)
    return :nada if Store.links(@contact).any?

    owner = owner_of(message.content)
    return :nada if owner.nil?

    said = @reader.forwarded(last_message: Rules.clean(words_since(message)), recent_messages: recent(message), owner: name_of(owner))
    return :nada if said.answer != 'sim' || said.confidence < MIN_CONFIDENCE
    return team('sigilo') if Store.private?(@contact) || Refusal.strange?(recent_words, names: [name_of(owner)])
    return team('sigilo_de_quem_cotou', owner) if Store.private?(owner) || Refusal.kept_secret?(owner, names: [name_of(@contact)])
    return :nada if Store.undone?(@contact, owner.id)

    moves = LL::Moves.new(owner)
    move = moves.find(nil)
    return team('finalizada', owner) if move.nil? || move.finished
    return team('contrato', owner) if move.contract?

    result = Store.link!(came: @contact, quoted: owner, state: LL::CONFIRMED, relation: said.relation.presence, source: 'orcamento_encaminhado',
                         move: saved(move), proof: 'orcamento')
    return :nada if result == :kept

    LL::Carry.new(owner, @contact).call
    LL::Notice.new(@conversation, relation: said.relation).confirmed(owner, moves, move)
    :vinculado
  end

  # ---------- 3. wrong number

  def wrong(message)
    link = Store.links(@contact).find { |item| item['role'] == LL::QUOTED && handed?(item) && item['state'] == LL::CONFIRMED }
    return :nada if link.nil? || Time.zone.parse(link['at'].to_s) < WRONG_WITHIN.ago
    # Somebody who already talked about the move is not a stranger.
    return :nada if incoming.where('messages.id < ?', message.id).where('messages.created_at > ?', link['at']).count > 2

    quoted = @account.contacts.find_by(id: link['contact_id'])
    return :nada if quoted.nil?

    Store.contest!(@contact, quoted, 'engano')
    LL::Carry.new(quoted, @contact).back!(link)
    talk = LL::Moves.new(quoted, remote: false).conversation
    note(talk, "O número final #{own_digits.last(4)} era engano. O atendimento voltou para esta conversa") if talk
    # The number the team typed is for the team to check, not for the client.
    say(quoted, wrong_text(quoted, link)) if talk && link['source'] == 'passou_numero' && assistant_on?(quoted) && open_hours?
    :engano
  end

  # ---------- 4. the value came out for who asked

  def value_out(message)
    link = Store.links(@contact).find { |item| item['role'] == LL::CAME && item['state'] == LL::CONFIRMED }
    other = link && @account.contacts.find_by(id: link['contact_id'])
    return :nada if other.nil? || message.reload.failed? || closed?(@conversation)

    LL::Carry.new(@contact, other).call
    # She is the one asking now: the quote is already where it was asked for.
    return :levado if !handed?(link) || incoming.where('messages.created_at > ?', Time.zone.parse(link['at']) + JUST_WROTE).exists?
    return :levado unless Store.warn_once!(@contact, "valor:#{message.id}")

    say(other, message.content, remember: false)
    :enviado
  end

  # ---------- 5. the team types a number that is not in the chat yet

  def by_hand(text, name)
    digits = self.class.numbers(text).first
    return if digits.nil? || same_phone?(digits)

    said = LL::Reader::Passed.new(action: 'continuar', same_person: false, name: name)
    (known(digits) || new_person(digits, said))&.tap { |person| conversation_with(person) }
  end

  def call_soon(other)
    Rotta::LinkedCallJob.set(wait: CALL_WAIT).perform_later(@conversation.id, other.id)
  end

  # "Tentar de novo" in the card, after a message that did not leave.
  def call_again(other)
    call = Store.link(@contact.reload, other.id).to_h['call'].to_h
    return unless call['status'] == 'failed'

    Store.annotate!(other, @contact, 'call' => call.merge('status' => 'waiting', 'retry' => call['retry'].to_i + 1))
    call_soon(other)
  end

  # ---------- the call to the number (Rotta::LinkedCallJob)

  # `self` is the conversation of who asked. Returns the time to try again, or nil.
  def call_other(other)
    link = Store.link(@contact.reload, other.id)
    return if link.nil? || link['state'] != LL::CONFIRMED || link.dig('call', 'status') != 'waiting'
    return called(other, 'talking') if talking?(other, link)
    # Asked by a person of the team: the assistant may be off with who asked.
    return called(other, 'off') unless link['by'] || assistant_on?(@contact)
    return next_opening unless open_hours?
    # Once for each person, unless the message did not leave and the team asked again.
    return called(other, 'again') unless Store.warn_once!(@contact, ["chamou:#{other.id}", link.dig('call', 'retry')].compact.join(':'))

    sent = say(other, first_text(other, link))
    called(other, sent ? 'sent' : 'failed')
    note(@conversation, sent ? "Isabela chamou #{name_of(other)} para continuar a mudança" : "Não consegui chamar #{name_of(other)}. Chame pelo chat")
    nil
  end

  def first_text(other, link)
    subject = LL::Moves.new(@contact, remote: false).find(link['move'])&.price ? 'o orçamento da mudança' : 'o atendimento da mudança'
    hello = "#{["Oi", first(other)].compact_blank.join(', ')}! Aqui é a Isabela, da Rotta Brasil Express."
    return "#{hello} Você pediu pra gente continuar por este número, então sigo com #{subject} por aqui. Pode falar comigo?" if link['same_person']

    who = first(@contact).presence || 'Uma pessoa da sua família'
    "#{hello} #{who} me passou o seu contato pra gente continuar #{subject} por aqui. Posso seguir com você?"
  end

  private

  def hand_over(other, said, digits, message)
    move = LL::Moves.new(@contact).open.first
    talking = said.action == 'ja_conversa'
    result = Store.link!(came: other, quoted: @contact, state: LL::CONFIRMED, source: 'passou_numero', proof: 'autorizou',
                         came_relation: (said.relation.presence unless said.same_person), same_person: (true if said.same_person),
                         move: (saved(move) if move), call: talking ? { 'status' => 'talking', 'number' => digits.last(4) } : self.class.waiting(digits))
    return :nada if result == :kept

    conversation_with(other)
    call_soon(other) unless talking
    note(@conversation, "#{name_of(other)} (final #{digits.last(4)}) continua esta mudança")
    LL::Carry.new(@contact, other).call
    served(message)
    :vinculado
  end

  # "Fala com meu marido" sounds like asking for a person: once the two are linked
  # nobody has to be called for that.
  def served(message)
    reason = @conversation.reload.additional_attributes.to_h[Rotta::PersonNeeded::KEY].to_h
    return unless reason['message_id'] == message.id && %w[pediu_atendente sem_resposta].include?(reason['category'])

    @conversation.with_lock do
      @conversation.update_labels(@conversation.label_list.reject { |label| Rotta::PersonNeeded.canonical(label) == Rotta::PersonNeeded::LABEL })
    end
  end

  # ---------- people

  def own_digits
    @contact.phone_number.to_s.gsub(/\D/, '').sub(/\A55(?=\d{10,11}\z)/, '')
  end

  def same_phone?(digits)
    LL::Proof.phone_key(digits) == LL::Proof.phone_key(own_digits)
  end

  def known(digits)
    found = LL::People.new(@account).by_phone(LL::Proof.phone_key(digits))
    found.max_by { |contact| [LL::Proof.same_phone?(digits, contact.phone_number) ? 1 : 0, contact.last_activity_at.to_i] }
  end

  # Nobody is created for a number that is not on WhatsApp.
  def new_person(digits, said)
    check = RottaHub::WhatsappCheck.new.call(digits)
    if check[:status] == 'missing'
      Store.no_whatsapp!(@contact, digits.last(4))
      return
    end

    phone = "+55#{digits.length == 10 && digits[2].to_i >= 6 ? digits.dup.insert(2, '9') : digits}"
    name = said.same_person ? name_of(@contact) : said.name.presence || check[:name].presence || "Contato de #{first(@contact)}"
    @account.contacts.find_by(phone_number: phone) || @account.contacts.create!(name: name, phone_number: phone)
  end

  def moving?(other)
    Store.link(@contact, other.id).nil? && LL::Moves.new(other).open.any?
  end

  def conversation_with(other)
    inbox = @conversation.inbox
    Rotta::TwinConversations.current(other, inbox) || @account.conversations.create!(
      inbox: inbox, contact: other, contact_inbox: ContactInboxBuilder.new(contact: other, inbox: inbox).perform
    )
  end

  def owner_of(text)
    body = quote_body(text)
    return if body.length < 80

    found = @account.messages.joins(:conversation).where(message_type: :outgoing, private: false).where('messages.created_at > ?', QUOTED_WITHIN.ago)
                    .where('messages.content LIKE ?', "%#{Quotes::TITLE}%").where.not(conversations: { contact_id: @contact.id })
                    .where('messages.content LIKE ?', "%#{Contact.sanitize_sql_like(price_of(text))}%")
                    .reorder(id: :desc).limit(400).pluck('conversations.contact_id', 'messages.content')
    ids = found.select { |_, content| quote_body(content) == body }.map(&:first).uniq
    ids = [] if own_quote?(body)
    @account.contacts.find_by(id: ids.first) if ids.one?
  end

  # The client sends back the quote that is already in this conversation.
  def own_quote?(body)
    @conversation.messages.where(message_type: :outgoing).where('messages.content LIKE ?', "%#{Quotes::TITLE}%")
                 .reorder(id: :desc).limit(10).pluck(:content).any? { |content| quote_body(content) == body }
  end

  # Letters and digits of the quote, from its title to the list: what comes after
  # is the same in every quote, and WhatsApp may cut it.
  def quote_body(text)
    LL.plain(text.to_s[/#{Regexp.escape(Quotes::TITLE)}.*?(?=DADOS OFICIAIS|\z)/m])
  end

  def price_of(text)
    text.to_s[/R\$\s*[\d.]+(?:,\d{2})?/].to_s.sub(/\s+/, ' ')
  end

  def handed
    Store.links(@contact).select { |item| item['source'] == 'passou_numero' && Time.zone.parse(item['at'].to_s) > 1.day.ago }
  end

  def closed?(conversation)
    conversation.label_list.map { |label| LL.stage_of(label) }.intersect?([*LL::CLOSED_STAGES, LL::FINISHED_STAGE])
  end

  def name_of(contact)
    LL.display_name(contact)
  end

  # A number or a nickname of symbols is not how somebody is greeted.
  def first(contact)
    name = LL.first_name(contact)
    name if name.length >= 3 && name != 'Contato'
  end

  def saved(move)
    { 'key' => move.key, 'freight_id' => move.freight.to_h['id'] }.compact
  end

  # ---------- messages

  def incoming
    @conversation.messages.where(message_type: :incoming, private: false)
  end

  def recent(message)
    list = @conversation.messages.where(private: false, message_type: [:incoming, :outgoing]).where('messages.id < ?', message.id)
                        .reorder(id: :desc).limit(CONTEXT_MESSAGES).to_a.reverse
    list.filter_map do |item|
      text = Rules.clean(item.content).squish
      { role: item.incoming? ? 'cliente' : 'empresa', content: text } if text.present?
    end
  end

  def words_since(message)
    around = incoming.where('messages.created_at > ?', message.created_at - 5.minutes).reorder(:id).limit(CONTEXT_MESSAGES)
    around.map { |item| self.class.quote?(item.content) ? '[orçamento encaminhado]' : item.content.presence || '[áudio ou arquivo]' }.join("\n")
  end

  def recent_words
    Refusal.texts(@contact, since: Refusal::RECENT.ago, limit: Refusal::RECENT_TEXTS).join("\n")
  end

  # The move was handed to this person, who did not come alone.
  def handed?(link)
    link['source'] == 'passou_numero' || link.dig('call', 'status') == 'sent'
  end

  def talking?(other, link)
    talk = LL::Moves.new(other, remote: false).conversation
    talk && talk.messages.where(message_type: :incoming, private: false).exists?(['messages.created_at > ?', Time.zone.parse(link['at']) - JUST_WROTE])
  end

  CALLED = {
    'again' => ['skipped', 'Esta pessoa já tinha sido chamada antes'],
    'talking' => ['done', 'Já está falando com a gente, ninguém precisou chamar'], 'sent' => ['done', 'Mensagem enviada pela Isabela'],
    'off' => ['skipped', 'A IA está desligada nesta conversa: chame você'], 'failed' => ['failed', 'A mensagem não saiu. Chame pelo chat']
  }.freeze

  def called(other, status)
    LL::Progress.new(@contact, other).set(LL::Progress::CALL, *CALLED.fetch(status))
    Store.annotate!(other, @contact, 'call' => Store.link(@contact, other.id)['call'].to_h.merge('status' => status == 'again' ? 'sent' : status, 'at' => Time.current.iso8601))
    nil
  end

  def wrong_text(quoted, link)
    "#{["Oi", first(quoted)].compact_blank.join(', ')}! Chamei no número final #{link.dig('call', 'number') || own_digits.last(4)}, mas a pessoa disse que é engano. " \
      'Pode conferir e me mandar de novo?'
  end

  # Sent and remembered by the n8n, as the messages of the follow-up: it never
  # turns the assistant off.
  def say(contact, text, remember: true)
    LL::Carry.n8n('chamar', para: contact.phone_number.to_s.gsub(/\D/, ''), texto: text, lembrar: remember).success?
  rescue RottaFollowUp::AdminClient::Error => e
    Rails.logger.error("[rotta] vinculo: chamar contact=#{contact.id} #{e.class}")
    false
  end

  def assistant_on?(contact)
    talk = LL::Moves.new(contact, remote: false).conversation
    jid = talk && RottaAiStatus::RemoteJid.for(talk)
    return false if jid.blank?

    # Unknown is not off: when the n8n is down nothing is sent either.
    [nil, 'active'].include?(RottaAiStatus::Client.new.statuses_for([jid])[jid])
  end

  def local
    Time.current.in_time_zone(RottaPickup::TIME_ZONE)
  end

  def open_hours?
    HOURS.cover?(local.hour)
  end

  def next_opening
    day = local.hour < HOURS.first ? local : local + 1.day
    day.change(hour: HOURS.first + 1, min: 0)
  end

  def note(conversation, text)
    conversation.messages.create!(account_id: conversation.account_id, inbox_id: conversation.inbox_id, message_type: :activity,
                                  content: "Mesma mudança · #{text}")
  end

  def team(why, other = nil)
    LL::Notice.new(@conversation).ask_team(why, other)
    :equipe
  end
end
