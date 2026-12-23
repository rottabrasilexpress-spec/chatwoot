# The hub freight a move of the chat is about, by the closest pickup day, and the
# delivery date the calendar shows: the chat's, or the contract's when the chat
# has none.
class Rotta::Calendar::FreightDates
  MAX_DISTANCE = 12
  # A contract that never went through is not the one being carried out.
  DEAD_CONTRACTS = %w[canceled expired refused failed].freeze

  def self.find(contact, pickup)
    return unless pickup

    list = Array(RottaHub::TrailStore.value_for(contact)&.dig('freights'))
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
