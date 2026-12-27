# Follows the conversation of a closed client and keeps the calendar's pickup and
# delivery days equal to what the team and the client agreed on in writing or by
# voice, and to the day each one really happened.
#
# The date only changes on its own when a person of the team stated or accepted
# it, in a message newer than the last change made by hand, and the day is really
# there. What only the client asked for or told, an offer nobody answered yet, a
# range for the delivery, a "talvez" or a jump of weeks waits for one click.
class Rotta::Calendar::DateWatch
  LABELS = [RottaPickup::CLOSED_LABEL, RottaPickup::FINISHED_LABEL].freeze
  CONTEXT = 30
  # Read again by hand: the whole period, not only the end of it.
  LONG_CONTEXT = 100
  # The whole move, from just before its pickup.
  WHOLE_CONTEXT = 250
  BEFORE_PICKUP = 2.days
  CONTEXT_WINDOW = 10.days
  # First reading of a move: only what has just been said is new.
  FIRST_READING = 20.minutes
  EVIDENCE_WINDOW = 3.days
  EVIDENCE_MESSAGES = 12
  # Voice notes listened to in one reading, the newest first.
  AUDIOS = 8
  LONG_AUDIOS = 24
  WHOLE_AUDIOS = 40
  # A delivery may be late without anybody changing the calendar.
  AFTER_DELIVERY = 12.days
  WITHOUT_DELIVERY = 15.days
  # How far back "foi entregue" is still news.
  PAST_DAYS = 15
  MIN_CONFIDENCE = 0.8
  MIN_TO_ASK = 0.6
  FAR_AWAY = 45
  FURTHEST = 200
  TEXT_LIMIT = 1200
  # Messages before the new ones that may give a day its meaning.
  NEARBY = 8
  AUDIO_MARK = '(áudio)'.freeze
  # WhatsApp ids made by the API, and by WhatsApp Web; a phone never makes one.
  API_ID = '3EB0'.freeze
  READY_MADE = /\b(parcela|pix|or[çc]amento|contrato|invent[áa]rio)\b/i
  ABOUT_DELIVERY = /entreg|cheg|descarreg|descarga|destino|desembarc|receb/
  ABOUT_PICKUP = /colet|carreg|buscar|busco|retirad|pass(?:ar?|o) ai/
  # "Agendamos o restante para amanhã" is about money, not about the truck.
  MONEY = /\b(pag\w*|pix|restante|parcelas?|boleto|cartao|comprovante|sinal|valor|transferenc\w+|deposit\w+|limite)\b/
  ABOUT_PEOPLE = /montador|montagem|desmont|\bmontar|ajudante|vistoria/
  ABOUT_TRUCK = /entreg|cheg|descarreg|descarga|desembarc|colet|carreg|buscar/
  HEDGED = /\b(talvez|capaz de|por ai|mais ou menos|em torno|na pior das hipoteses|acho que|provavel\w*|possivel\w*|quem sabe|tentar|tentamos|vou ver|vamos ver|vou verificar|vou confirmar|se (?:der|tudo der|conseguir\w*|chegar)|a confirmar|sem certeza)\b/
  # "Entregue", "foi descarregado", "coletamos": it happened.
  HAPPENED = /\b(entregu\w+|entregou|entregamos|entregaram|descarreg\w+|desembar\w+|cheg(?:ou|aram|ando|uei|amos)|colet(?:ad[oa]s?|ou|amos|aram)|carreg(?:ad[oa]s?|ou|amos|aram|ando)|finaliz(?:ad[oa]s?|ou|amos)|saiu (?:daqui|dai|agora|hoje)|receb\w+ (?:tudo|a mudanca|as coisas|os moveis|minhas|meus|nossas|nossos))\b/
  STATED = {
    'delivery' => /\b(entregues?|entregou|entregamos|entregaram|descarregad[oa]s?|descarregou|descarregamos|descarregaram|desembarcad[oa]s?|finalizad[oa]s?)\b/,
    'pickup' => /\b(coletad[oa]s?|coletou|coletamos|coletaram|carregad[oa]s?|carregou|carregamos|carregaram)\b/
  }.freeze
  # "Deu tudo certo, obrigada!": said after the delivery day, it is over.
  THANKS = /\b(obrigad\w+|agradec\w+|gratidao|parabens|recomend\w+|amei|adorei|excelente|maravilh\w+|otim[oa]s?|nota (?:10|dez|mil)|deu (?:tudo )?certo|tudo certo|tudo certinho)\b/
  # "A Rotta agradece a confiança", "foi um prazer".
  FAREWELL = /\b(confianca|preferencia|foi um prazer|conte (?:sempre )?(?:com a gente|conosco|com nos))\b/
  ARRIVED = /\b(cheg(?:ou|aram)|receb\w+|entreg\w+|descarreg\w+|deu (?:tudo )?certo|recomend\w+)\b/
  COMPLAINT = /\b(quebr\w+|falt\w+|danific\w+|risc(?:ou|ad\w+|aram)|amass\w+|estrag\w+|perd\w+|sumi\w+|reclam\w+|avari\w*|cade|ainda nao|nao cheg\w+|atras\w+|prejuizo)\b/
  NOT_YET = /\b(nao|ainda|quase|sera|vai|vao|seria|pode|podem|consegue\w*|falta\w*|quando|se)\b/
  # "Já foi coletada, tá bom?" tells; "já foi coletada?" asks.
  POLITE_END = /[\s,.]+(?:ta bom|ta ok|ta|ok|beleza|blz|viu|combinado|tudo bem)\s*\?+\s*\z/
  # WhatsApp replies arrive as "> quoted text", a line and "**Reply:**"; the
  # quote of a voice note or photo is its raw data.
  REPLY = /\A(?<quote>.*?)\n-{3,}\s*\*\*Reply:\*\*\s*(?<answer>.+)\z/m
  RAW_MEDIA = /\{.*"(?:URL|directPath|mediaKey)".*/m
  PLACEHOLDER = /\A(?:\[(?:audio|voice|image|document|file|video|sticker|ptt)[^\]]*\]|📁\s*[a-z]+message)\z/i

  class << self
    def follows?(conversation)
      return false if conversation.nil? || conversation.inbox.email? || !conversation.label_list.intersect?(LABELS)

      pickup = conversation.rotta_pickup
      pickup.present? && !over?(pickup) && !delivered?(conversation, pickup)
    end

    # On the day itself the truck may still arrive and not unload.
    def delivered?(conversation, pickup)
      day = pickup.delivery_on
      day.present? && day < RottaPickup.today && RottaMovePlan.find(conversation)&.done?('delivery', day)
    end

    # Long after the delivery nothing in the conversation is about this move.
    def over?(pickup)
      limit = pickup.delivery_on ? pickup.delivery_on + AFTER_DELIVERY : pickup.starts_on + WITHOUT_DELIVERY
      limit < RottaPickup.today
    end

    def about_dates?(text, sent_at)
      Rotta::Calendar::DateMentions.any?(text, sent_at) || I18n.transliterate(text.to_s).downcase.match?(HAPPENED)
    end

    # Thanks only mean the end from the delivery day on.
    def goodbye?(conversation, text)
      day = conversation.rotta_pickup&.delivery_on
      day.present? && day <= RottaPickup.today && I18n.transliterate(text.to_s).downcase.match?(THANKS)
    end

    def text_of(message)
      content = answer_of(message.content.to_s.strip)
      return content if content.present? && !content.match?(PLACEHOLDER)

      spoken = Rotta::Calendar::AudioText.of(message)
      spoken.present? ? "#{AUDIO_MARK} #{spoken}" : ''
    end

    def answer_of(content)
      reply = content.match(REPLY)
      return content unless reply

      quote = reply[:quote].gsub(/^\s*>\s?/, '').sub(RAW_MEDIA, '(mídia)').squish
      "(em resposta a: “#{quote.truncate(160)}”) #{reply[:answer].strip}"
    end

    # Isabela and the system write through the same user as the team; ready-made
    # texts repeat old dates.
    def side_of(message, text)
      return 'cliente' if message.incoming?
      return 'quadro pronto' if ready_made?(text)

      by_team?(message) ? 'equipe' : 'assistente'
    end

    # How the message left WhatsApp tells who wrote it: typed in the chat, or on
    # the phone, which leaves no mark but an id the API never makes.
    def by_team?(message)
      attributes = message.content_attributes.to_h
      return true if attributes['uazapi_track_source'] == 'chatwoot-human'
      return false if attributes['uazapi_was_sent_by_api']

      attributes['uazapi_from_me'].present? || (message.source_id.present? && !message.source_id.start_with?(API_ID))
    end

    def ready_made?(text)
      return false if text.start_with?(AUDIO_MARK)

      GlobalAiAssistant::Copilot::Wording.finance?(text) || text.lines.count { |line| line.strip.present? } >= 6 ||
        (text.length > 280 && text.match?(READY_MADE))
    end
  end

  def initialize(conversation, reader: Rotta::Calendar::DateReader.new)
    @conversation = conversation
    @reader = reader
  end

  # dry_run reads and decides without saving anything; since reads again what was
  # said from that moment on; suggest never changes a date, only proposes;
  # patient waits for the file of a voice note that is still arriving; whole
  # reads the move from its pickup on, to find what really happened with it.
  def call(dry_run: false, since: nil, suggest: false, patient: true, whole: false)
    @pickup = @conversation.rotta_pickup
    return { status: 'sem_data' } unless @pickup

    @whole = whole
    @since = whole ? @pickup.starts_on.in_time_zone(RottaPickup::TIME_ZONE) - BEFORE_PICKUP : since

    @plan = dry_run ? RottaMovePlan.find(@conversation) || RottaMovePlan.new(RottaMovePlan.blank_row(@conversation.id)) : RottaMovePlan.for(@conversation)
    load_messages
    return { status: 'aguarda_audio' } if patient && waiting_audio?
    return { status: 'nada_novo' } if @fresh.empty?

    decisions = about_dates? ? decide_all(suggest) : []
    return { status: 'lido', decisions: decisions } if dry_run

    save(decisions)
  end

  private

  def load_messages
    limit, audios = reach
    rows = @conversation.messages.where(private: false, message_type: %i[incoming outgoing])
                        .where('created_at >= ?', @whole ? @since : CONTEXT_WINDOW.ago)
                        .includes(:attachments, :sender).reorder(id: :desc).limit(limit).to_a
    waiting = rows.select { |message| Rotta::Calendar::AudioText.pending?(message) }
    Rotta::Calendar::AudioText.listen(waiting.first(audios))
    # What was erased, or never left, was not said.
    @rows = rows.reverse.reject { |message| message.content_attributes.to_h['deleted'] || (message.outgoing? && message.failed?) }.index_by(&:id)
    last_read = @plan.scanned_id
    @context = @rows.values.filter_map do |message|
      text = self.class.text_of(message)
      next if text.blank?

      fresh = last_read.positive? && @since.nil? ? message.id > last_read : message.created_at >= (@since || FIRST_READING.ago)
      { id: message.id, at: message.created_at, from: self.class.side_of(message, text), text: text.squish.first(TEXT_LIMIT), new: fresh }
    end
    @fresh = @context.select { |item| item[:new] }
  end

  # How many messages and voice notes one reading goes back.
  def reach
    return [WHOLE_CONTEXT, WHOLE_AUDIOS] if @whole

    @since ? [LONG_CONTEXT, LONG_AUDIOS] : [CONTEXT, AUDIOS]
  end

  # A voice note whose file has not arrived is read on the next pass.
  def waiting_audio?
    @rows.values.any? do |message|
      message.id > @plan.scanned_id && message.created_at > FIRST_READING.ago && Rotta::Calendar::AudioText.pending?(message)
    end
  end

  # A reading may start with a voice note that says nothing about days.
  def about_dates?
    @context.last(@fresh.size + NEARBY).any? { |item| self.class.about_dates?(item[:text], item[:at]) } ||
      @fresh.any? { |item| self.class.goodbye?(@conversation, item[:text]) }
  end

  def agenda
    profile = RottaHub::NewMove.calendar_profile(@conversation.contact)
    day = ->(value) { value && Rotta::Calendar::DateReader.day_text(value) }
    { coleta: day.call(@pickup.starts_on), coleta_ate: day.call(@pickup.ends_on), dia_da_coleta: pickup_moment, entrega: day.call(delivery_on),
      dia_da_entrega: delivery_moment, rota: [profile['origin'], profile['destination']].compact_blank.join(' -> ').first(160) }
  end

  def pickup_moment
    return 'já passou' if collected?

    @pickup.starts_on > RottaPickup.today ? 'ainda vai chegar' : 'é hoje'
  end

  def delivery_moment
    return (finished? ? 'sem data, e o cliente já está em Finalizados' : nil) if delivery_on.nil?
    return 'é hoje' if delivery_on == RottaPickup.today

    delivery_on < RottaPickup.today ? 'já passou' : 'ainda vai chegar'
  end

  def collected?
    (@pickup.ends_on || @pickup.starts_on) < RottaPickup.today || @plan.done?('pickup', @pickup.starts_on)
  end

  def finished?
    @conversation.label_list.include?(RottaPickup::FINISHED_LABEL)
  end

  # The contract's delivery day when the chat has none.
  def delivery_on
    @delivery_on ||= Rotta::Calendar::FreightDates.delivery(@pickup, Rotta::Calendar::FreightDates.find(@conversation.contact, @pickup)).first
  end

  # ---------- deciding ----------

  # The last word about each day is the one that counts; the pickup goes first
  # because the delivery is measured from it.
  def decide_all(suggest)
    events = @reader.read(agenda: agenda, messages: @context).sort_by.with_index { |event, index| [event[:message_id], index] }
    decisions = %w[pickup delivery].filter_map do |kind|
      final(events.select { |event| event[:kind] == kind }.filter_map { |event| decide(event) }).tap do |item|
        @new_pickup = item[:date] if item && kind == 'pickup' && item[:action] == 'change'
      end
    end
    decisions.each { |item| item.merge!(action: 'ask', reason: item[:done] ? 'feita' : 'conferir') if item[:action] == 'change' && only_suggested?(item, suggest) }
    decisions.reject! { |item| item[:done] && @plan.dismissed?(item[:kind], item[:message_id]) }
    # Once delivered, nothing about the pickup is left to ask.
    decisions.reject! { |item| item[:kind] == 'pickup' && item[:action] == 'ask' } if decisions.any? { |item| item[:kind] == 'delivery' && happened_for_sure?(item) }
    decisions
  end

  # Read again by hand, older messages only suggest. In the reading of the whole
  # move, what the team said that happened is a fact; the plans are old news.
  def only_suggested?(item, suggest)
    suggest || (@whole && !item[:done])
  end

  def happened_for_sure?(item)
    item[:done] && item[:action] != 'ask'
  end

  # The team said it happened: "o montador vai sexta" does not undo that.
  def final(items)
    items.reverse.find { |item| happened_for_sure?(item) } || items.last
  end

  # nil when the reading is not backed by the messages; otherwise what to do:
  # 'change' the date, 'ask' a person, or only 'mark' that it happened.
  def decide(event)
    source = @fresh.find { |item| item[:id] == event[:message_id] }
    return if source.nil? || !quoted?(event, source) || event[:confidence] < MIN_TO_ASK
    return happened(event, source) if event[:status] == 'done'
    return thanked(event, source) if event[:status] == 'thanked'

    source = answer_to(event, source)
    return if !dated?(event, source) || something_else?(event, source) || current?(event) || !possible?(event) || settled_by_hand?(event, source)

    team = team_word(event, source)
    item = item_from(event, source, team)
    return item.merge(action: 'ask', reason: 'qual') if event[:status] != 'proposed' && which_one?(event, source)
    return item.merge(action: 'ask', reason: 'pedido') if source[:from] == 'cliente' && (event[:status] == 'asked' || team.nil? || !wrote?(team, event[:date]))
    # A question waits for its answer, which is read when it comes.
    return if source[:from] == 'equipe' && question?(source)
    return item.merge(action: 'ask', reason: 'proposta') if event[:status] == 'proposed'
    return unless event[:status] == 'agreed'

    reason = doubt(event, source, team)
    item.merge(action: reason ? 'ask' : 'change', reason: reason)
  end

  # "Consegue dia 27?" and, in the next bubble, "Fechou": the answer decides.
  def answer_to(event, source)
    answer = @fresh.find { |item| item[:id] == event[:team_message_id] && item[:from] == 'equipe' && item[:id] > source[:id] }
    event[:status] == 'agreed' && source[:from] == 'cliente' && answer && !answer[:text].strip.end_with?('?') ? answer : source
  end

  # The message of the team behind the day: the one the AI points at or, when the
  # client chose between the days offered, the offer.
  def team_word(event, source)
    pointed = @context.find { |item| item[:id] == event[:team_message_id] && item[:from] == 'equipe' && item[:id] <= source[:id] }
    return pointed if event[:status] != 'agreed' || (pointed && wrote?(pointed, event[:date]))

    recent(source).reverse.find { |item| item[:from] == 'equipe' && wrote?(item, event[:date]) } || pointed
  end

  # Money, the assembler or the helpers, with nobody talking about the truck.
  # "Pode ser dia 28, já faço o pix" still decides the day.
  def something_else?(event, source)
    quote = fold(event[:quote])
    said = quote.split.size > 2 ? quote : fold(source[:text])
    return true if said.match?(MONEY) && !said.match?(ABOUT_TRUCK)
    return false if fold(source[:text]).match?(ABOUT_TRUCK)

    nearby = recent(source).last(5).map { |item| fold(item[:text]) }
    nearby.any? { |text| text.match?(ABOUT_PEOPLE) } && nearby.none? { |text| text.match?(ABOUT_TRUCK) }
  end

  # "Entregue", "foi descarregado". The team's word goes to the calendar; the
  # client's waits for one click, unless that is already the day there or the
  # team had already moved the client to "Finalizados".
  def happened(event, source)
    return if asks?(source) || !happened_on?(event, source) || !recent_past?(event)

    item = item_from(event, source, nil).merge(done: true)
    sure = event[:clear] && event[:confidence] >= MIN_CONFIDENCE && (stated?(event, source) || received_by_client?(event, source))
    return (item.merge(action: 'mark') if sure || (source[:from] == 'cliente' && event[:kind] == 'delivery')) if current?(event)
    return if settled_by_hand?(event, source)

    sure ? item.merge(action: 'change') : item.merge(action: 'ask', reason: 'feita')
  end

  def received_by_client?(event, source)
    said = fold(event[:quote])
    finished? && source[:from] == 'cliente' && event[:kind] == 'delivery' && said.match?(HAPPENED) && !said.match?(NOT_YET)
  end

  # The team thanks for payments all the time: from it, only a farewell counts.
  # On the day itself "obrigada" may be for the news that the truck is coming.
  def thanked(event, source)
    said = fold(source[:text])
    return if source[:from] == 'equipe' && !said.match?(FAREWELL)
    return if event[:kind] != 'delivery' || delivery_on.nil? || delivery_on > day_of(source) || event[:confidence] < MIN_CONFIDENCE
    return if asks?(source) || !said.match?(THANKS) || said.match?(COMPLAINT) || said.match?(MONEY)
    return if delivery_on == day_of(source) && !said.match?(ARRIVED)

    item_from(event.merge(date: delivery_on, until: nil, status: 'done'), source, nil).merge(done: true, action: 'mark')
  end

  def asks?(source)
    said = fold_words(source[:text]).strip
    said.end_with?('?') && !said.match?(POLITE_END)
  end

  def item_from(event, source, team)
    said = said_in(event, source)
    { kind: event[:kind], date: event[:date], until: event[:until], quote: plain_quote(said ? said[:text] : event[:quote]),
      message_id: source[:id], at: source[:at], by: author(team || source), said_by: author(said || source),
      audio: (said || source)[:text].start_with?(AUDIO_MARK) }
  end

  # "Combinado" says nothing to whoever reads the history: the sentence with the
  # day in it does. nil when the quote is already that.
  def said_in(event, source)
    return if event[:status] == 'done' || wrote?(source, event[:date])

    recent(source).reverse.find { |item| wrote?(item, event[:date]) }
  end

  def plain_quote(text)
    text.delete_prefix(AUDIO_MARK).strip.truncate(160)
  end

  # The quote is in the message, and the message is somebody's word.
  def quoted?(event, source)
    quote = fold(event[:quote])
    quote.length >= 2 && fold(source[:text]).include?(quote) && %w[cliente equipe].include?(source[:from])
  end

  # Somebody wrote that day a moment ago.
  def dated?(event, source)
    [event[:date], event[:until]].compact.all? { |day| recent(source).any? { |item| wrote?(item, day) } }
  end

  def happened_on?(event, source)
    day = day_of(source)
    return true if event[:date] == day

    event[:date] < day && (wrote?(source, event[:date]) || (event[:date] == day - 1 && fold(source[:text]).match?(/\bontem\b/)))
  end

  def recent_past?(event)
    oldest = @whole ? @since.to_date : RottaPickup.today - PAST_DAYS
    first = event[:kind] == 'delivery' ? [@new_pickup || @pickup.starts_on, oldest].max : oldest
    event[:date].between?(first, RottaPickup.today)
  end

  def stated?(event, source)
    said = fold(event[:quote])
    source[:from] == 'equipe' && said.match?(STATED.fetch(event[:kind])) && !said.match?(NOT_YET)
  end

  def recent(source)
    @context.select { |item| item[:id] <= source[:id] && item[:at] >= source[:at] - EVIDENCE_WINDOW }.last(EVIDENCE_MESSAGES)
  end

  # Pickup or delivery? With the truck still to load and nobody talking about
  # arriving, it is the pickup. From the pickup day on, a new day for the pickup
  # needs somebody talking about it. A person chooses when it is not clear.
  def which_one?(event, source)
    said = recent(source).last(5).map { |item| fold(item[:text]) }
    return !(event[:clear] && said.any? { |text| text.match?(ABOUT_PICKUP) }) if event[:kind] == 'pickup' && begun?(source)

    loaded = collected? || said.any? { |text| text.match?(ABOUT_DELIVERY) || text.match?(STATED['pickup']) }
    return event[:kind] == 'delivery' unless loaded

    !event[:clear]
  end

  def begun?(source)
    day_of(source) >= @pickup.starts_on
  end

  def day_of(item)
    item[:at].in_time_zone(RottaPickup::TIME_ZONE).to_date
  end

  def wrote?(item, day)
    %w[cliente equipe].include?(item[:from]) && Rotta::Calendar::DateMentions.new(item[:text], item[:at]).days(loose: true).include?(day)
  end

  # "Consigo amanhã" and, in the next bubble, "pode ser?".
  def question?(source)
    after = @context.select { |item| item[:id] >= source[:id] }.take_while { |item| item[:from] != 'cliente' }
    after.any? { |item| item[:from] == 'equipe' && item[:text].strip.end_with?('?') }
  end

  def doubt(event, source, team)
    # The client is arranging another move: a day may be about that one.
    return 'conferir' if RottaHub::NewMove.waiting?(@conversation.contact)
    return 'conferir' if event[:confidence] < MIN_CONFIDENCE || (event[:kind] == 'delivery' && maybe_delivered?(source))
    return 'intervalo' if event[:kind] == 'delivery' && event[:until]
    return 'incerto' if [source, team].compact.any? { |item| item[:from] == 'equipe' && fold_words(item[:text]).match?(HEDGED) }

    now = event[:kind] == 'delivery' ? delivery_on : @pickup.starts_on
    return 'conferir' if @plan.done?(event[:kind], now)

    'longe' if now && (event[:date] - now).to_i.abs > FAR_AWAY
  end

  # After the delivery day, "remarca para sexta" may be the assembly.
  def maybe_delivered?(source)
    return true if @plan.requests.dig('delivery', 'reason') == 'feita'

    delivery_on.present? && delivery_on < day_of(source) && recent(source).last(5).none? { |item| fold(item[:text]).match?(ABOUT_DELIVERY) }
  end

  def current?(event)
    return delivery_on == event[:date] && event[:until].nil? if event[:kind] == 'delivery'

    window = @pickup.ends_on && @pickup.ends_on > @pickup.starts_on ? @pickup.ends_on : nil
    @pickup.starts_on == event[:date] && window == event[:until]
  end

  def possible?(event)
    today = RottaPickup.today
    return false unless event[:date].between?(today, today + FURTHEST)

    event[:kind] == 'pickup' || event[:date] >= (@new_pickup || @pickup.starts_on)
  end

  def settled_by_hand?(event, source)
    at = @plan.set_by_person_at(event[:kind])
    at.present? && source[:at] <= at
  end

  def author(item)
    return 'cliente' if item[:from] == 'cliente'

    @rows[item[:id]]&.sender.try(:name).presence || 'equipe'
  end

  # ---------- saving ----------

  def save(decisions)
    entries = change(decisions.select { |item| item[:action] == 'change' })
    marked = decisions.select { |item| happened_for_sure?(item) }
    @plan.mark_done!(marked.to_h { |item| [item[:kind], item[:date]] }, proof: marked.to_h { |item| [item[:kind], proof_from(item)] })
    remember(decisions)
    @conversation.reload.rotta_pickup&.broadcast_schedule_change if marked.any? && entries.empty?
    # What the whole reading found about the past is in the history of the
    # calendar: no pop-up and no new line in an old conversation.
    entries = entries.reject { |entry| entry['done'] } if @whole
    Rotta::Calendar::DateChange.new(@conversation).announce(entries)
    { status: 'lido', changed: entries.pluck('kind'), decisions: decisions }
  end

  def change(items)
    return [] if items.empty?

    days = items.to_h { |item| [item[:kind], [item[:date], item[:until]]] }
    origin = items.to_h { |item| [item[:kind].to_sym, item.slice(:by, :said_by, :quote, :message_id, :audio, :done).select { |_, value| value }] }
    Rotta::Calendar::DateChange.new(@conversation).apply!(days, origin: origin.merge(source: 'ai'))
  rescue ActiveRecord::RecordInvalid => e
    Rails.logger.warn("[Rotta::Calendar] date not changed conversation=#{@conversation.display_id} #{e.message.first(120)}")
    []
  end

  # One open question for the pickup and one for the delivery.
  def remember(decisions)
    @plan.change! do |plan|
      requests = plan.requests.reject { |kind, item| answered?(item) || decisions.any? { |one| one[:kind] == kind } }
      decisions.each do |item|
        next if item[:action] != 'ask' || plan.dismissed?(item[:kind], item[:message_id])

        requests[item[:kind]] = request_from(item)
      end
      read = { 'scanned_id' => [plan.scanned_id, @context.last[:id]].max, 'requests' => requests }
      read['reviewed_id'] = read['scanned_id'] if @whole
      { watch: plan.watch.merge(read) }
    end
  end

  # An offer of the team is over once the client has written again.
  def answered?(request)
    request['reason'] == 'proposta' && @fresh.any? { |item| item[:from] == 'cliente' && item[:id] > request['message_id'].to_i }
  end

  # How the calendar knows that it happened, to be shown beside it.
  def proof_from(item)
    { 'quote' => item[:quote], 'by' => item[:by], 'said_by' => item[:said_by], 'audio' => item[:audio].presence, 'message_id' => item[:message_id],
      'at' => item[:at].iso8601 }.compact
  end

  def request_from(item)
    { 'kind' => item[:kind], 'date' => item[:date].iso8601, 'until' => item[:until]&.iso8601, 'quote' => item[:quote], 'reason' => item[:reason],
      'by' => item[:by], 'said_by' => item[:said_by], 'audio' => item[:audio].presence, 'message_id' => item[:message_id],
      'at' => item[:at].iso8601 }.compact
  end

  def fold(text)
    I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9]+/, ' ').strip
  end

  def fold_words(text)
    I18n.transliterate(text.to_s).downcase
  end
end
