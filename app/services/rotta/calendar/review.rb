# The day of a pickup or a delivery passed and nobody told the calendar whether
# it happened: the AI reads the whole conversation of the move, from the pickup
# on, and only marks it with a sentence that proves it. Once a day for each move,
# and only while somebody still writes there.
class Rotta::Calendar::Review
  # Each one reads hundreds of messages: a few at a time.
  PER_RUN = 2
  # The team is probably still talking about it.
  QUIET = 30.minutes

  def self.call(account)
    return 0 unless Rotta::Calendar::DateReader.available?

    due(account).first(PER_RUN).each { |conversation| Rotta::MoveReviewJob.perform_later(conversation.id) }.size
  end

  def self.due(account)
    today = RottaPickup.today
    list = account.conversations.tagged_with(Rotta::Calendar::Moves::LABELS, any: true).joins(:rotta_pickup)
                  .where(rotta_pickups: { starts_on: ...today }).where.not(id: RottaPickup.over.select(:conversation_id))
                  .where(last_activity_at: ..QUIET.ago).includes(:rotta_pickup, { taggings: :tag }, :contact).to_a.uniq
    plans = RottaMovePlan.load(list)
    unproved = list.select { |conversation| unproved?(conversation, plans[conversation.id], today) }
    last_ids = Message.where(conversation_id: unproved.map(&:id), private: false, message_type: %i[incoming outgoing])
                      .reorder(nil).group(:conversation_id).maximum(:id)
    unproved.select { |conversation| last_ids[conversation.id].to_i > (plans[conversation.id]&.reviewed_id || 0) }
            .sort_by { |conversation| conversation.rotta_pickup.starts_on }.reverse
  end

  def self.unproved?(conversation, plan, today)
    return false if plan&.reviewed_on == today.iso8601

    pickup = conversation.rotta_pickup
    freight = Rotta::Calendar::FreightDates.find(conversation.contact, pickup)
    delivery_on, = Rotta::Calendar::FreightDates.delivery(pickup, freight)
    outcome = Rotta::Calendar::Outcome.new(pickup: pickup, delivery_on: delivery_on, plan: plan,
                                           finished: conversation.label_list.exclude?(RottaPickup::CLOSED_LABEL))
    return false if outcome.over?

    waiting = outcome.to_h.select { |_, by| by.nil? }.keys
    (waiting.include?('delivery') && delivery_on.present? && delivery_on < today) ||
      (waiting.include?('pickup') && (pickup.ends_on || pickup.starts_on) < today)
  end
  private_class_method :unproved?
end
