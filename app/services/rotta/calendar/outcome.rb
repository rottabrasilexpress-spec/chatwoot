# Whether the pickup and the delivery of a move already happened, and how the
# chat knows: somebody said it ('said'), the client went to "Finalizados"
# ('label') or, for the pickup, the move was delivered ('delivered'). A paid
# parcel is not a proof: people pay before the truck loads or arrives.
#
# Only a move that is over gets crossed out on the calendar. One that was only
# collected is still on the road.
class Rotta::Calendar::Outcome
  # In "Finalizados" without a delivery day: until this long after the pickup it
  # may still be on the road.
  ROAD_DAYS = 15

  # Of the move a freight is about.
  def self.of(pickup, freight)
    labels = pickup.conversation.label_list
    delivery_on, = Rotta::Calendar::FreightDates.delivery(pickup, freight)
    new(pickup: pickup, delivery_on: delivery_on, plan: RottaMovePlan.find(pickup.conversation),
        finished: labels.include?(RottaPickup::FINISHED_LABEL) && labels.exclude?(RottaPickup::CLOSED_LABEL))
  end

  def initialize(pickup:, delivery_on:, plan: nil, finished: false)
    @pickup = pickup
    @delivery_on = delivery_on
    @plan = plan
    @finished = finished
    @today = RottaPickup.today
  end

  # { 'pickup' => 'label', 'delivery' => nil }
  def to_h
    @to_h ||= { 'pickup' => pickup, 'delivery' => delivery }
  end

  def over?
    to_h['delivery'].present? || (@finished && @delivery_on.nil? && loaded < @today - ROAD_DAYS)
  end

  private

  # The label often comes while the truck is still on the road: a delivery is
  # only over once its day has passed.
  def delivery
    return if @delivery_on.nil?
    return 'said' if @plan&.done?('delivery', @delivery_on)

    'label' if @finished && @delivery_on < @today
  end

  def pickup
    return 'said' if @plan&.done?('pickup', @pickup.starts_on)
    return 'delivered' if delivery

    'label' if @finished && loaded <= @today
  end

  def loaded
    @pickup.ends_on || @pickup.starts_on
  end
end
