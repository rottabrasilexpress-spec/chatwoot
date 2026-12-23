# A closed client whose delivery day is only in the contract: the chat gets the
# same day, so the header, the reminders and the calendar agree. A day a person
# took off on purpose stays off.
class Rotta::Calendar::DeliveryFiller
  def initialize(account)
    @account = account
  end

  def call
    waiting = @account.conversations.tagged_with(RottaPickup::CLOSED_LABEL).joins(:rotta_pickup).where(rotta_pickups: { delivery_on: nil })
                      .where.not(id: RottaPickup.over.select(:conversation_id))
                      .includes(:contact, :rotta_pickup).to_a
    plans = RottaMovePlan.load(waiting)
    waiting.count { |conversation| fill(conversation, plans[conversation.id]) }
  end

  private

  def fill(conversation, plan)
    return false if removed_by_hand?(plan)

    pickup = conversation.with_lock do
      current = RottaPickup.find_by(conversation_id: conversation.id)
      next if current.nil? || current.delivery_on

      freight = Rotta::Calendar::FreightDates.find(conversation.contact, current)
      day, = Rotta::Calendar::FreightDates.delivery(current, freight)
      next if day.nil? || RottaHub::ClosedLabel::MADE_STATES.exclude?(freight.dig('docs', 'contract', 'state'))

      RottaPickup.save_for!(conversation, starts_on: current.starts_on.iso8601, ends_on: current.ends_on&.iso8601, delivery_on: day.iso8601,
                                          note: current.note, origin: { source: 'contract' })
    end
    pickup&.broadcast_schedule_change
    pickup.present?
  rescue StandardError => e
    Rails.logger.warn("[Rotta::Calendar] delivery not filled conversation=#{conversation.display_id} error=#{e.class}")
    false
  end

  def removed_by_hand?(plan)
    last = plan&.date_log.to_a.reverse.find { |entry| entry['kind'] == 'delivery' }
    last.present? && last['to'].nil? && last['source'] == 'person'
  end
end
