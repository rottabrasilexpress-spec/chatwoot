# The hub freight a move of the chat is about, by the closest pickup day, and the
# delivery date the calendar shows: the chat's, or the contract's when the chat
# has none.
class Rotta::Calendar::FreightDates
  MAX_DISTANCE = 12
  CONVERSATIONS = 10
  # A contract that never went through is not the one being carried out.
  DEAD_CONTRACTS = %w[canceled expired refused failed].freeze

  def self.find(contact, pickup)
    return unless pickup

    list = RottaHub::Cancellation.live(RottaHub::TrailStore.value_for(contact)&.dig('freights'))
    ranked = list.filter_map do |freight|
      day = RottaPickup.parse_date(freight['collection_date'])
      distance = day && distance_to(pickup, day)
      [distance, dead?(freight) ? 1 : 0, freight] if distance && distance <= MAX_DISTANCE
    end
    ranked.min_by { |distance, dead, _| [dead, distance] }&.last
  end

  def self.delivery(pickup, freight)
    return [pickup.delivery_on, 'chat'] if pickup.delivery_on

    day = freight && RottaPickup.parse_date(freight['delivery_date'])
    day && day >= pickup.starts_on ? [day, 'contract'] : [nil, nil]
  end

  # Both days the calendar shows for this freight, or the contract's when no move
  # of the chat is about it. The payments follow them: people agree on another
  # day by message and the contract stays as it was signed.
  def self.shown(contact, freight, pickup = pickup_for(contact, freight))
    contract = { 'collection_date' => freight.to_h['collection_date'], 'delivery_date' => freight.to_h['delivery_date'] }
    return contract if pickup.nil?

    signed = RottaPickup.parse_date(contract['collection_date'])
    collection = signed&.between?(pickup.starts_on, pickup.ends_on || pickup.starts_on) ? signed : pickup.starts_on
    { 'collection_date' => collection.iso8601, 'delivery_date' => delivery(pickup, freight).first&.iso8601 }
  end

  def self.pickup_for(contact, freight)
    return if contact.nil? || freight.to_h['id'].blank?

    contact.conversations.includes(:rotta_pickup, :contact).order(last_activity_at: :desc).limit(CONVERSATIONS)
           .filter_map { |conversation| conversation.rotta_pickup || RottaPickup.from_name(conversation) }
           .find { |pickup| find(contact, pickup)&.dig('id') == freight['id'] }
  end

  def self.dead?(freight)
    DEAD_CONTRACTS.include?(freight.dig('docs', 'contract', 'state'))
  end

  def self.distance_to(pickup, day)
    last = pickup.ends_on || pickup.starts_on
    return 0 if day.between?(pickup.starts_on, last)

    [(day - pickup.starts_on).to_i.abs, (day - last).to_i.abs].min
  end
  private_class_method :distance_to
end
