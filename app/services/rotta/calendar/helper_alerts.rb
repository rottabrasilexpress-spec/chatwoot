# "A equipe já foi contratada?": the question the team gets while the pickup or
# the delivery is close and nobody has confirmed the helpers, or who takes the
# furniture apart and puts it together, yet.
# One question for each client, with everything that is missing at the pickup and
# at the delivery. "Já contratei" answers for everybody; "Ainda não" quiets the
# whole client, only for the person who clicked: all of them come back together
# in the morning, and on the day itself once more, after lunch.
class Rotta::Calendar::HelperAlerts
  DAYS_AHEAD = 5
  KINDS = { 'origin' => 'pickup', 'destination' => 'delivery' }.freeze
  ROLES = { 'helper' => :helpers, 'fitter' => :fitters }.freeze
  LIMIT = 60
  MORNING = 8
  AFTERNOON = 14

  def initialize(account, user, moves: Rotta::Calendar::Moves.new(account, user))
    @account = account
    @user = user
    @moves = moves
  end

  # rows: what this person is asked now. waiting: how many are still open.
  def call
    today = RottaPickup.today
    clients = @moves.between(today, today + DAYS_AHEAD).map { |move| rows_of(move, today) }
    clients = clients.select { |rows| rows.any? { |row| soon?(row) } }.sort_by { |rows| [rows.pluck(:day).min, rows.first[:name].to_s] }
    { waiting: clients.flatten.count { |row| soon?(row) }, rows: clients.reject { |rows| quiet?(rows.first[:id]) }.flatten.first(LIMIT) }
  end

  def later!(items)
    items.first(LIMIT).group_by { |item| item[:id].to_i }.each do |id, parts|
      back = self.class.asks_again_at(today: parts.any? { |part| part[:days].to_i <= 0 })
      Redis::Alfred.set(key(id), '1', ex: (back - Time.current).ceil)
    end
  end

  # The next morning. On the day of the move, who answers in the morning is
  # asked once more in the afternoon.
  def self.asks_again_at(today:, now: Time.current.in_time_zone(RottaPickup::TIME_ZONE))
    return now.change(hour: AFTERNOON) if today && now.hour < AFTERNOON - 1

    (now + 1.day).change(hour: MORNING)
  end

  private

  # Everything the client still needs, the delivery too, even when it is later
  # than the days we look at: it is all asked at once.
  def rows_of(move, today)
    RottaMovePlan::PLACES.product(ROLES.to_a).filter_map do |place, (role, field)|
      needed = move[field][place]
      day = day_of(move, place, today)
      next unless needed[:status] == 'pending' && day && day >= today && !move[:done][KINDS[place]]

      { id: move[:id], contact_id: move[:contact_id], name: move[:name], photo: move[:photo], place: place, kind: KINDS[place], role: role,
        count: needed[:count], items: needed[:items], day: day, days: (day - today).to_i, city: move[place == 'origin' ? :origin : :destination] }.compact
    end
  end

  def day_of(move, place, today)
    return move[:delivery_on] if place == 'destination'

    # Inside a pickup window that has already begun, today is the day.
    move[:ends_on] && today.between?(move[:starts_on], move[:ends_on]) ? today : move[:starts_on]
  end

  def soon?(row)
    row[:days] <= DAYS_AHEAD
  end

  def quiet?(conversation_id)
    Redis::Alfred.get(key(conversation_id)).present?
  end

  def key(conversation_id)
    "rotta_calendar:later:#{@account.id}:#{@user.id}:#{conversation_id}"
  end
end
