# The contract and the inventory the client still has to sign. ClickSign closes
# a document on its deadline, and the driver signing first hides that the client
# never did: the team is told in time, with the message for the client ready.
class Rotta::Calendar::Signatures
  DOCS = %w[contract inventory].freeze
  WAITING = %w[sent viewed partial].freeze
  # The message that goes with the document covers the first day.
  FRESH = 20.hours
  # A link that ends at 0h56 really ends the night before.
  SMALL_HOURS = 5.hours
  # An expired document is worth redoing while the move is still recent.
  EXPIRED_DAYS = 30
  URGENT = %w[today tomorrow].freeze
  ORDER = %w[today wrong tomorrow expired waiting].freeze
  # What the team writes when it asks the client to sign.
  ASKED = ['%assinar%', '%assinatura%', '%clicksign%'].freeze
  # "Parar de cobrar": kept in the conversation, for the whole team, with the
  # document it was about. The same document sent again is a new one: it asks.
  STOPPED = 'rotta_signature_stop'.freeze

  def self.stop!(conversation, doc, envelope_id, by:)
    change_stops(conversation) { |stops| stops.merge(doc => { 'envelope_id' => envelope_id.to_s, 'by' => by, 'at' => Time.current.iso8601 }) }
  end

  def self.resume!(conversation, doc)
    change_stops(conversation) { |stops| stops.except(doc) }
  end

  def self.stopped?(attributes, item)
    envelope = attributes.to_h.dig(STOPPED, item[:doc], 'envelope_id')
    envelope.present? && envelope == item[:envelope_id].to_s
  end

  def self.change_stops(conversation)
    conversation.with_lock do
      attributes = (conversation.additional_attributes || {}).deep_dup
      conversation.update!(additional_attributes: attributes.merge(STOPPED => yield(attributes[STOPPED].to_h)))
    end
  end

  # Of the freight a move is about: one line for each document the client has
  # not signed. level: 'fresh' is not asked yet; 'expired' has to be sent again.
  # A finished move is over for the client: nobody goes after a signature then.
  def self.of(contact, freight, finished: false, now: Time.current)
    return [] if finished || RottaHub::Cancellation.canceled?(freight)

    DOCS.filter_map do |key|
      doc = freight.to_h.dig('docs', key).to_h
      client = Array(doc['signers']).find { |signer| signer['role'] == 'customer' }
      next if client.nil? || %w[signed refused].include?(client['status'])

      deadline = time(doc['deadline_at'])
      level = level_of(doc, client, deadline, contact, now)
      next if level.nil? || (level == 'expired' && (deadline.nil? || deadline < now - EXPIRED_DAYS.days))

      { doc: key, level: level, state: doc['state'], envelope_id: doc['envelope_id'], sent_at: doc['sent_at'], deadline_at: doc['deadline_at'],
        last_on: deadline && last_day(deadline), days: deadline && (last_day(deadline) - day(now)).to_i, driver_signed: driver_signed?(doc), can_remind: doc['can_remind'] == true }.compact
    end
  end

  def self.level_of(doc, client, deadline, contact, now)
    return 'expired' if doc['state'] == 'expired'
    return unless WAITING.include?(doc['state'])
    return 'wrong' if wrong_number?(client, contact)

    left = deadline && (last_day(deadline) - day(now)).to_i
    return 'today' if left && left <= 0
    return 'tomorrow' if left == 1

    sent = time(doc['sent_at'])
    sent.nil? || sent <= now - FRESH ? 'waiting' : 'fresh'
  end

  def self.wrong_number?(client, contact)
    sent = RottaHub::PhoneKey.for_hub(client['phone'])
    own = RottaHub::PhoneKey.for_contact(contact.phone_number)
    sent.present? && own.present? && sent != own
  end

  def self.driver_signed?(doc)
    Array(doc['signers']).any? { |signer| signer['role'] == 'driver' && signer['status'] == 'signed' }
  end

  def self.time(value)
    Time.zone.parse(value.to_s)
  rescue ArgumentError
    nil
  end

  def self.day(moment)
    moment.in_time_zone(RottaPickup::TIME_ZONE).to_date
  end

  def self.last_day(deadline)
    day(deadline - SMALL_HOURS)
  end
  private_class_method :change_stops, :last_day, :level_of, :wrong_number?, :driver_signed?, :time, :day

  def initialize(account, user, moves:)
    @account = account
    @user = user
    @moves = moves
  end

  # What this person is told now. Quiet for everybody a while after somebody
  # asked the client, in the conversation or with the ClickSign reminder.
  def rows
    open = @moves.recent.flat_map { |move| move[:signing].reject { |item| item[:level] == 'fresh' }.map { |item| [move, item] } }
    known = conversations(open.map { |move, _| move[:id] })
    list = open.filter_map do |move, item|
      conversation_id, attributes = known[move[:id]]
      next if self.class.stopped?(attributes, item) || snooze.on?(item[:doc], move[:id])

      asked = item[:level] == 'expired' ? nil : last_asked(conversation_id, item)
      next if asked && Time.zone.parse(asked[:at]) > self.class.pause_for(item[:level]).ago

      move.slice(:id, :contact_id, :name, :photo, :starts_on, :over).merge(item, freight_id: move[:freight][:id], asked: asked)
    end
    list.sort_by { |row| [ORDER.index(row[:level]), row[:days] || 99, row[:name].to_s] }
  end

  # The closer the deadline, the sooner it comes back.
  def self.pause_for(level)
    return 4.hours if URGENT.include?(level)

    level == 'expired' ? 3.days : 20.hours
  end

  private

  def snooze
    @snooze ||= Rotta::Calendar::Snooze.new(@account, @user)
  end

  def conversations(display_ids)
    return {} if display_ids.empty?

    @account.conversations.where(display_id: display_ids.uniq).pluck(:display_id, :id, :additional_attributes)
            .to_h { |display_id, id, attributes| [display_id, [id, attributes]] }
  end

  def last_asked(conversation_id, item)
    [asked_in_chat(conversation_id, item), reminder(item)].compact.max_by { |asked| Time.zone.parse(asked[:at]) }
  end

  def asked_in_chat(conversation_id, item)
    message = Message.where(conversation_id: conversation_id, message_type: :outgoing, private: false)
                     .where('created_at > ?', item[:sent_at] || 7.days.ago)
                     .where('content ILIKE ANY (ARRAY[?])', ASKED).reorder(id: :desc).first
    message && { at: message.created_at.iso8601, by: message.sender.try(:name).to_s.split.first, how: 'chat' }.compact
  end

  def reminder(item)
    saved = Redis::Alfred.get("rotta_hub:reminder:#{@account.id}:#{item[:envelope_id]}")
    value = saved && JSON.parse(saved)
    value && value['at'] && { at: value['at'], by: value['agent'].to_s.split.first, how: 'clicksign' }.compact
  rescue JSON::ParserError
    nil
  end
end
