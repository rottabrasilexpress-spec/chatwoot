# The moves of whoever asked for the quote, put together from what the chat
# already keeps: the move profile, the moves before it (RottaHub::NewMove), the
# quotes sent, the pickup date, the labels and the hub trail. Reads only.
class Rotta::LinkedQuotes::Moves
  LL = Rotta::LinkedQuotes
  Proof = LL::Proof
  MADE_STATES = RottaHub::ClosedLabel::MADE_STATES
  # The calculator is asked over the network and the assistant waits 10 seconds.
  QUOTES_TIMEOUT = 4
  # A quote for another route only counts as another move while it is recent.
  QUOTE_IS_RECENT = 90.days
  VALID_FOR = 7.days
  ROUTE_LINE = /^[^\p{L}\n]*(ORIGEM|DESTINO|COLETA|CLIENTE)\s*:\s*\*?\s*(.+)$/
  CALENDAR = /\A(?:\d{1,2}|20\d{2}|\d{1,2}o|#{Proof::MONTHS.join('|')}|#{Proof::MONTHS.map { |month| month.first(3) }.join('|')}|
              segunda|terca|quarta|quinta|sexta|sabado|domingo|feira|dias?|de|do|da|a|e|ou|ate|entre|comeco|inicio|meio|final|fim|mes|semana|
              quinzena|primeira|hoje|amanha|proxim[ao]|que|vem)\z/x
  NO_LABEL = %w[caio-atencao arquivado arquivados].freeze

  Move = Struct.new(:origin, :destination, :date_text, :days, :ranges, :price, :quoted_at, :freight, :finished, :closing, :profile, keyword_init: true) do
    def key
      [origin, destination].map { |text| Proof.place(text, own: true)&.city }.join('>')
    end

    def places
      @places ||= [origin, destination].map { |text| Proof.place(text, own: true) }
    end

    def contract
      freight.to_h.dig('docs', 'contract', 'state')
    end

    # The contract is out, or the team is on it.
    def contract?
      closing || MADE_STATES.include?(contract)
    end

    def expired?
      quoted_at.present? && quoted_at < VALID_FOR.ago
    end

    def route
      [origin, destination].compact_blank.join(' para ') if origin.present? && destination.present?
    end

    # "18 de janeiro" and "18/01/2027 até 20/01" as whole dates; the text as it
    # is when no day is known.
    def pickup_dates
      found = Proof.days(date_text)
      return [date_text.presence, nil] unless found.size.between?(1, 2)

      from = (quoted_at || Time.current).to_date
      dates = found.map do |year, month, day|
        from = year ? Date.new(year, month, day) : Proof.next_day(from, month, day)
      end
      dates.map { |date| date.strftime('%d/%m/%Y') }
    end

    # What a person who proved the move may hear. Never an address or a document.
    def quote(stage)
      date, date_until = pickup_dates
      { 'origin' => origin.presence, 'destination' => destination.presence, 'date' => date, 'date_until' => date_until,
        'price' => price, 'sent_on' => quoted_at&.in_time_zone(RottaPickup::TIME_ZONE)&.to_date&.iso8601, 'expired' => expired?, 'stage' => stage }
        .reject { |field, value| field == 'date_until' && value.nil? }
    end
  end

  # `remote`: false reads only the database (the text that goes with every answer).
  def initialize(contact, remote: true)
    @contact = contact
    @remote = remote
  end

  def all
    @all ||= merge([current, *quoted_apart.reject { |move| move.key == current&.key }, *past].compact)
  end

  def open
    all.reject(&:finished)
  end

  # The one the link is about, then the move in progress.
  def find(saved)
    saved = saved.to_h
    all.find { |move| saved['freight_id'].present? && move.freight.to_h['id'] == saved['freight_id'] } ||
      all.find { |move| saved['key'].present? && move.key == saved['key'] } || open.first || all.first
  end

  # The names the company has for the person: the one on the chat, the one on the
  # quotes and the one registered on the hub.
  def names
    ([LL.display_name(@contact)] + trail.pluck('name') + quotes.filter_map { |quote| lines_of(quote)['CLIENTE'] }).compact_blank.uniq
  end

  def conversation
    conversations.first
  end

  def conversations
    @conversations ||= @contact.conversations.joins(:inbox).where(inboxes: { channel_type: 'Channel::Api' })
                               .includes(:rotta_pickup).order(last_activity_at: :desc, id: :desc).limit(5).to_a
  end

  # The stage on the label, an archived client's too, in the words of the team.
  def stage
    label = stages.find { |item| NO_LABEL.exclude?(item) }
    name = label && stage_name(label)
    archived? ? ['Arquivado', name].compact.join(', antes em ') : name
  end

  private

  def archived?
    conversation.present? && conversation.rotta_archived?
  end

  def stage_name(label)
    { 'clientes-fechados' => 'Cliente fechado', 'finalizados' => 'Finalizado', 'emitir-contrato' => 'Emitir contrato', 'kelvin' => 'Com o Kelvin' }[label] ||
      Rotta::AutomaticLabels::ClosingNotice::LABEL_TITLES[label] || label.tr('-', ' ').capitalize
  end

  def stages
    @stages ||= begin
      labels = conversation&.label_list.to_a
      labels += Array(conversation.additional_attributes.to_h['rotta_archived_previous_labels']) if archived?
      labels.map { |label| LL.stage_of(label) }.uniq
    end
  end

  def profile
    value = @contact.custom_attributes.to_h[RottaHub::NewMove::PROFILE_KEY]
    value.is_a?(Hash) ? value : {}
  end

  def trail
    @trail ||= Array(RottaHub::TrailStore.value_for(@contact).to_h['freights']).reject { |freight| freight['status'].to_s.match?(/cancel/i) }
  end

  # The freight in progress: the new move's, or the last one that was made.
  def freight
    new_move = RottaHub::NewMove.current(@contact)
    return trail.find { |item| item['id'] == new_move['freight_id'] } if new_move

    trail.max_by { |item| item['created_at'].to_s }
  end

  # A client who is moving again still carries the label of the move before.
  def current
    return @current if defined?(@current)

    again = RottaHub::NewMove.waiting?(@contact)
    pickup = conversation && RottaHub::NewMove.pickup(conversation)
    last = newest_quote
    lines = last ? lines_of(last) : {}
    text = profile['move_date'].presence || lines['COLETA']
    move = build(origin: placed(profile['origin'], lines['ORIGEM']), destination: placed(profile['destination'], lines['DESTINO']),
                 text: text, pickup: pickup, freight: freight, profile: profile,
                 price: last ? last['value'].to_f : money(profile['budget_value']), at: last && time(last['at']),
                 finished: !again && stages.include?(LL::FINISHED_STAGE), closing: !again && stages.intersect?(LL::CLOSED_STAGES))
    @current = (move if move.route || move.freight)
  end

  # The newest quote of the route on the profile, unless it is about the client's
  # previous move.
  def newest_quote
    since = RottaHub::NewMove.since(@contact)
    route = route_key(profile['origin'], profile['destination'])
    quotes.find do |quote|
      next false if since && time(quote['at']).to_i < since.to_i

      lines = lines_of(quote)
      [nil, route].include?(route_key(lines['ORIGEM'], lines['DESTINO'])) || route.nil?
    end
  end

  def route_key(*texts)
    places = texts.map { |text| Proof.place(text, own: true)&.city }
    places.join('>') if places.all?
  end

  # The same client asked for the price of two routes: two possible moves.
  def quoted_apart
    since = RottaHub::NewMove.since(@contact)
    quotes.filter_map do |quote|
      at = time(quote['at'])
      next if at.nil? || at < QUOTE_IS_RECENT.ago || (since && at < since)

      lines = lines_of(quote)
      move = build(origin: lines['ORIGEM'], destination: lines['DESTINO'], text: lines['COLETA'], price: quote['value'].to_f, at: at)
      move if move.route
    end
  end

  def past
    Array(RottaHub::NewMove.value_for(@contact)['past']).filter_map do |item|
      old = item['profile'].to_h
      pickup = item['pickup'].to_h
      move = build(origin: old['origin'], destination: old['destination'], text: old['move_date'], price: money(old['budget_value']), finished: true,
                   freight: Array(RottaHub::TrailStore.value_for(@contact).to_h['freights']).find { |freight| freight['id'] == item['freight_id'] })
      move.days += [pickup['starts_on']].compact.flat_map { |day| Proof.days(day) }
      move if move.route
    end
  end

  def build(origin:, destination:, text:, pickup: nil, freight: nil, profile: {}, price: nil, at: nil, finished: false, closing: false)
    ranges = pickup ? [[pickup.starts_on, pickup.ends_on || pickup.starts_on]] : []
    shown = pickup ? pickup.date_label : text
    Move.new(origin: city(origin), destination: city(destination), date_text: day_text(shown), days: Proof.days(text) + Proof.days(freight.to_h['collection_date']),
             ranges: ranges, price: price&.positive? ? price : nil, quoted_at: at, freight: freight, finished: finished, closing: closing, profile: profile)
  end

  # The same route quoted again is the same move, with the newest amount. A move
  # that is over never hides the new one of the same route.
  def merge(moves)
    moves.each_with_object([]) do |move, list|
      list << move unless list.any? { |kept| kept.key == move.key && kept.finished == move.finished }
    end
  end

  # The same for the day: the field is free text and may hold an address. Only
  # words of the calendar pass.
  def day_text(text)
    words = text.to_s.squish
    return words if words.length <= 60 && Proof.plain(words).split.all? { |word| word.match?(CALENDAR) }

    words[%r{\b\d{1,2}/\d{1,2}(?:/\d{2,4})?\b}].to_s
  end

  def placed(*texts)
    texts.find { |text| Proof.place(text, own: true) }
  end

  # Only the city leaves here, whatever somebody typed in the field.
  def city(text)
    clean = text.to_s.gsub(/\([^)]*\)|[*_~]/, ' ').squish
    place = Proof.place(clean, own: true)
    return unless place

    # As it was typed, accents and all, only when it is the city and nothing else.
    parts = clean.split(%r{\s*[,/;|]\s*|\s+[-–]\s+|-(?=[A-Za-z]{2}\z)}).compact_blank
    name = parts.reverse.find { |part| Proof.plain(part) == place.city } || place.city.split.map(&:capitalize).join(' ')
    state = place.state&.upcase
    state && !name.match?(/\b#{state}\z/) ? "#{name}/#{state}" : name
  end

  def quotes
    @quotes ||= begin
      data = Timeout.timeout(QUOTES_TIMEOUT) { RottaHub::QuoteHistory.new(@contact).call } if @remote
      Array(data.to_h['quotes'])
    rescue StandardError => e
      Rails.logger.warn("[rotta] vinculo: orcamentos indisponiveis #{e.class}")
      []
    end
  end

  def lines_of(quote)
    (@lines ||= {})[quote['code']] ||= quote['text'].to_s.gsub(/[*_~]/, '').scan(ROUTE_LINE).reverse.to_h.transform_values(&:squish)
  end

  def money(text)
    whole, decimals = text.to_s.match(/(\d{1,3}(?:\.\d{3})+|\d+)(?:,(\d{1,2}))?/)&.captures
    "#{whole.delete('.')}.#{decimals || 0}".to_f if whole
  end

  def time(value)
    Time.zone.parse(value.to_s)
  rescue ArgumentError
    nil
  end
end
