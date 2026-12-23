# Whether the pickup and the delivery of a move already happened, and how the
# chat knows: somebody said it ('said'), the client went to "Finalizados"
# ('label'), the parcel due on that day was paid ('paid') or, for the pickup, the
# move was delivered ('delivered'). What happened gets crossed out on the calendar.
class Rotta::Calendar::Outcome
  PARCELS = { 'pickup' => 'coleta', 'delivery' => 'entrega' }.freeze

  def initialize(pickup:, delivery_on:, plan: nil, finished: false, freight: nil)
    @pickup = pickup
    @delivery_on = delivery_on
    @plan = plan
    @finished = finished
    @paid = Array(freight&.dig('payments', 'stages')).select { |stage| stage['paid'] == true }.pluck('key')
    @today = RottaPickup.today
  end

  # { 'pickup' => 'label', 'delivery' => nil }
  def to_h
    @to_h ||= { 'pickup' => pickup, 'delivery' => delivery }
  end

  private

  # The label often comes while the truck is still on the road: a delivery is
  # only over once its day has passed.
  def delivery
    return if @delivery_on.nil?
    return 'said' if @plan&.done?('delivery', @delivery_on)

    known_by('delivery') if @delivery_on < @today
  end

  def pickup
    return 'said' if @plan&.done?('pickup', @pickup.starts_on)
    return 'delivered' if delivery

    loaded = @pickup.ends_on || @pickup.starts_on
    return 'label' if @finished && loaded <= @today

    known_by('pickup') if loaded < @today
  end

  def known_by(kind)
    return 'label' if @finished

    'paid' if @paid.include?(PARCELS.fetch(kind))
  end
end
