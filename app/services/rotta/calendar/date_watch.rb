# Follows the conversation of a closed client and keeps the calendar's pickup and
# delivery days equal to what the team and the client agreed on in writing or by
# voice.
#
# The date only changes on its own when a person of the team stated or accepted
# it, in a message newer than the last change made by hand, and the day is really
# written there. What only the client asked for, an offer nobody answered yet, a
# range for the delivery, a "talvez" or a jump of weeks waits for one click.
class Rotta::Calendar::DateWatch
  LABELS = [RottaPickup::CLOSED_LABEL, RottaPickup::FINISHED_LABEL].freeze
  CONTEXT = 24
  CONTEXT_WINDOW = 10.days
  # First reading of a move: only what has just been said is new.
  FIRST_READING = 20.minutes
  EVIDENCE_WINDOW = 3.days
  EVIDENCE_MESSAGES = 12
  AUDIO_WAIT = 1.hour
  AFTER_DELIVERY = 2.days
  WITHOUT_DELIVERY = 15.days
  MIN_CONFIDENCE = 0.7
  MIN_TO_ASK = 0.6
  FAR_AWAY = 45
  FURTHEST = 200
  TEXT_LIMIT = 700
  READY_MADE = /\b(parcela|pix|or[çc]amento|contrato|invent[áa]rio)\b/i
  ABOUT_DELIVERY = /entreg|cheg|descarreg|descarga|destino|desembarc|receb/
  HEDGED = /\b(talvez|capaz de|por ai|mais ou menos|em torno|na pior das hipoteses|acho que|provavel\w*|possivel\w*|quem sabe|tentar|tentamos|vou ver|vamos ver|vou verificar|vou confirmar|se (?:der|tudo der|conseguir\w*|chegar)|a confirmar|sem certeza)\b/
  PLACEHOLDER = /\A\[(?:audio|voice|image|document|file|video|sticker|ptt)[^\]]*\]\z/i

  class << self
    def follows?(conversation)
      return false if conversation.nil? || conversation.inbox.email? || !conversation.label_list.intersect?(LABELS)

      pickup = conversation.rotta_pickup
      pickup.present? && !over?(pickup)
    end

    # Long after the delivery nothing in the conversation is about this move.
    def over?(pickup)
      limit = pickup.delivery_on ? pickup.delivery_on + AFTER_DELIVERY : pickup.starts_on + WITHOUT_DELIVERY
      limit < RottaPickup.today
    end

    def text_of(message)
      content = message.content.to_s.strip
      return content if content.present? && !content.match?(PLACEHOLDER)

      message.attachments.filter_map { |file| file.meta.to_h['transcribed_text'].presence }.join(' ').strip
    end

    # Isabela and the system write through the same user as the team: how the
    # message left WhatsApp tells them apart. Ready-made texts repeat old dates.
    def side_of(message, text)
      return 'cliente' if message.incoming?
      return 'quadro pronto' if ready_made?(text)

      attributes = message.content_attributes.to_h
      by_hand = attributes['uazapi_track_source'] == 'chatwoot-human' || attributes['uazapi_was_sent_by_api'] == false
      by_hand ? 'equipe' : 'assistente'
    end

    def ready_made?(text)
      GlobalAiAssistant::Copilot::Wording.finance?(text) || text.lines.count { |line| line.strip.present? } >= 6 ||
        (text.length > 280 && text.match?(READY_MADE))
    end
  end

  def initialize(conversation, reader: Rotta::Calendar::DateReader.new)
    @conversation = conversation
    @reader = reader
  end

  # dry_run reads and decides without saving anything; since reads again what was
  # said from that moment on; suggest never changes a date, only proposes.
  def call(dry_run: false, since: nil, suggest: false)
    @since = since
    @pickup = @conversation.rotta_pickup
    return { status: 'sem_data' } unless @pickup

    @plan = dry_run ? (@conversation.rotta_move_plan || RottaMovePlan.new(conversation: @conversation)) : RottaMovePlan.for(@conversation)
    load_messages
    return { status: 'aguarda_audio' } if waiting_audio?
    return { status: 'nada_novo' } if @fresh.empty?

    events = @reader.read(agenda: agenda, messages: @context)
    # The last word about each day is the one that counts; the pickup goes first
    # because the delivery is measured from it.
    decisions = %w[pickup delivery].filter_map do |kind|
      events.select { |event| event[:kind] == kind }.filter_map { |event| decide(event) }.last.tap do |item|
        @new_pickup = item[:date] if item && kind == 'pickup' && item[:action] == 'change'
      end
    end
    # Read again by hand: older messages only suggest.
    decisions.each { |item| item.merge!(action: 'ask', reason: item[:reason] || 'conferir') if item[:action] == 'change' } if suggest
    return { status: 'lido', decisions: decisions } if dry_run

    entries = change(decisions.select { |item| item[:action] == 'change' })
    remember(decisions)
    Rotta::Calendar::DateChange.new(@conversation).announce(entries)
    { status: 'lido', changed: entries.pluck('kind'), decisions: decisions }
  end

  private

  def load_messages
    since = CONTEXT_WINDOW.ago
    rows = @conversation.messages.where(private: false, message_type: %i[incoming outgoing]).where('created_at >= ?', since)
                        .includes(:attachments, :sender).reorder(id: :desc).limit(CONTEXT).to_a.reverse
    @rows = rows.reject { |message| message.content_attributes.to_h['deleted'] }.index_by(&:id)
    last_read = @plan.scanned_id
    @context = @rows.values.filter_map do |message|
      text = self.class.text_of(message)
      next if text.blank?

      fresh = last_read.positive? && @since.nil? ? message.id > last_read : message.created_at >= (@since || FIRST_READING.ago)
      { id: message.id, at: message.created_at, from: self.class.side_of(message, text), text: text.squish.first(TEXT_LIMIT), new: fresh }
    end
    @fresh = @context.select { |item| item[:new] }
  end

  def waiting_audio?
    @rows.values.any? do |message|
      message.id > @plan.scanned_id && message.created_at > AUDIO_WAIT.ago && message.created_at > FIRST_READING.ago && self.class.text_of(message).blank? &&
        message.attachments.any? { |file| file.file_type.to_s == 'audio' }
    end
  end

  def agenda
    profile = @conversation.contact&.custom_attributes.to_h['rotta_move_profile'].to_h
    day = ->(value) { value && Rotta::Calendar::DateReader.day_text(value) }
    { coleta: day.call(@pickup.starts_on), coleta_ate: day.call(@pickup.ends_on), dia_da_coleta_passou: collected?, entrega: day.call(delivery_on),
      rota: [profile['origin'], profile['destination']].compact_blank.join(' -> ').first(160) }
  end

  def collected?
    (@pickup.ends_on || @pickup.starts_on) < RottaPickup.today
  end

  # The contract's delivery day when the chat has none.
  def delivery_on
    @delivery_on ||= Rotta::Calendar::FreightDates.delivery(@pickup, Rotta::Calendar::FreightDates.find(@conversation.contact, @pickup)).first
  end

  # ---------- deciding ----------

  # nil when the reading is not backed by the messages; otherwise what to do:
  # 'change' the date, or 'ask' a person.
  def decide(event)
    source = @fresh.find { |item| item[:id] == event[:message_id] }
    return if source.nil? || !backed?(event, source) || event[:confidence] < MIN_TO_ASK
    return if current?(event) || !possible?(event) || settled_by_hand?(event, source)

    team = @context.find { |item| item[:id] == event[:team_message_id] && item[:from] == 'equipe' && item[:id] <= source[:id] }
    item = event.slice(:kind, :date, :until).merge(quote: event[:quote], message_id: source[:id], at: source[:at], by: author(team || source))
    return item.merge(action: 'ask', reason: 'qual') if event[:status] != 'proposed' && which_one?(event, source)
    return item.merge(action: 'ask', reason: 'pedido') if source[:from] == 'cliente' && (event[:status] == 'asked' || team.nil? || !wrote?(team, event[:date]))
    # A question waits for its answer, which is read when it comes.
    return if source[:from] == 'equipe' && question?(source)
    return item.merge(action: 'ask', reason: 'proposta') if event[:status] == 'proposed'
    return unless event[:status] == 'agreed'

    reason = doubt(event, source, team)
    item.merge(action: reason ? 'ask' : 'change', reason: reason)
  end

  # The quote is in the message and somebody wrote that day a moment ago.
  def backed?(event, source)
    quote = fold(event[:quote])
    return false if quote.length < 2 || fold(source[:text]).exclude?(quote) || %w[cliente equipe].exclude?(source[:from])

    [event[:date], event[:until]].compact.all? { |day| recent(source).any? { |item| wrote?(item, day) } }
  end

  def recent(source)
    @context.select { |item| item[:id] <= source[:id] && item[:at] >= source[:at] - EVIDENCE_WINDOW }.last(EVIDENCE_MESSAGES)
  end

  # Pickup or delivery? With the truck still to load and nobody talking about
  # arriving, it is the pickup. A person chooses when it is not clear.
  def which_one?(event, source)
    about_delivery = recent(source).last(5).any? { |item| fold(item[:text]).match?(ABOUT_DELIVERY) }
    return event[:kind] == 'delivery' unless collected? || about_delivery

    !event[:clear]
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
    return 'conferir' if event[:confidence] < MIN_CONFIDENCE
    return 'intervalo' if event[:kind] == 'delivery' && event[:until]
    return 'incerto' if [source, team].compact.any? { |item| item[:from] == 'equipe' && fold_words(item[:text]).match?(HEDGED) }

    now = event[:kind] == 'delivery' ? delivery_on : @pickup.starts_on
    'longe' if now && (event[:date] - now).to_i.abs > FAR_AWAY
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

  def change(items)
    return [] if items.empty?

    days = items.to_h { |item| [item[:kind], [item[:date], item[:until]]] }
    origin = items.to_h { |item| [item[:kind].to_sym, item.slice(:by, :quote, :message_id)] }
    Rotta::Calendar::DateChange.new(@conversation).apply!(days, origin: origin.merge(source: 'ai'))
  rescue ActiveRecord::RecordInvalid => e
    Rails.logger.warn("[Rotta::Calendar] date not changed conversation=#{@conversation.display_id} #{e.message.first(120)}")
    []
  end

  # One open question for the pickup and one for the delivery.
  def remember(decisions)
    plan = RottaMovePlan.for(@conversation).reload
    plan.with_lock do
      requests = plan.requests.reject { |kind, item| answered?(item) || decisions.any? { |one| one[:kind] == kind } }
      decisions.each do |item|
        next if item[:action] != 'ask' || Array(plan.watch['dismissed']).include?("#{item[:kind]}:#{item[:message_id]}")

        requests[item[:kind]] = request_from(item)
      end
      plan.update!(watch: plan.watch.merge('scanned_id' => [plan.scanned_id, @context.last[:id]].max, 'requests' => requests))
    end
  end

  # An offer of the team is over once the client has written again.
  def answered?(request)
    request['reason'] == 'proposta' && @fresh.any? { |item| item[:from] == 'cliente' && item[:id] > request['message_id'].to_i }
  end

  def request_from(item)
    { 'kind' => item[:kind], 'date' => item[:date].iso8601, 'until' => item[:until]&.iso8601, 'quote' => item[:quote], 'reason' => item[:reason],
      'by' => item[:by], 'message_id' => item[:message_id], 'at' => item[:at].iso8601 }.compact
  end

  def fold(text)
    I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9]+/, ' ').strip
  end

  def fold_words(text)
    I18n.transliterate(text.to_s).downcase
  end
end
