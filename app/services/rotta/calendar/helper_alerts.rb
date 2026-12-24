# "A equipe já foi contratada?": the question the team gets while the pickup or
# the delivery is close and nobody has confirmed the helpers, or who takes the
# furniture apart and puts it together, yet.
# "Já contratei" answers for everybody; "Ainda não" only quiets it for the
# person who clicked, and it comes back sooner the closer the day is.
class Rotta::Calendar::HelperAlerts
  DAYS_AHEAD = 5
  KINDS = { 'origin' => 'pickup', 'destination' => 'delivery' }.freeze
  ROLES = { 'helper' => :helpers, 'fitter' => :fitters }.freeze
  LIMIT = 30

  def initialize(account, user, moves: Rotta::Calendar::Moves.new(account, user))
    @account = account
    @user = user
    @moves = moves
  end

  # rows: what this person is asked now. waiting: how many are still open.
  def call
    today = RottaPickup.today
    open = @moves.between(today, today + DAYS_AHEAD).flat_map { |move| rows_of(move, today) }
    open = open.sort_by { |row| [row[:day], row[:kind] == 'pickup' ? 0 : 1, row[:name].to_s] }
    { waiting: open.size, rows: open.reject { |row| quiet?(row) }.first(LIMIT) }
  end

  def later!(items)
    items.first(LIMIT).each do |item|
      role = item[:role].presence || 'helper'
      next unless RottaMovePlan::PLACES.include?(item[:place]) && ROLES.key?(role)

      Redis::Alfred.set(key(item[:id].to_i, item[:place], role), '1', ex: self.class.pause_for(item[:days].to_i).to_i)
    end
  end

  # Asked again in the next morning-ish while there is time, every few hours at
  # the end.
  def self.pause_for(days)
    return 20.hours if days > 2

    days.positive? ? 5.hours : 2.hours
  end

  private

  def rows_of(move, today)
    RottaMovePlan::PLACES.product(ROLES.to_a).filter_map do |place, (role, field)|
      needed = move[field][place]
      day = day_of(move, place, today)
      next unless needed[:status] == 'pending' && day && day.between?(today, today + DAYS_AHEAD) && !move[:done][KINDS[place]]

      { id: move[:id], contact_id: move[:contact_id], name: move[:name], photo: move[:photo], place: place, kind: KINDS[place], role: role,
        count: needed[:count], items: needed[:items], day: day, days: (day - today).to_i, city: move[place == 'origin' ? :origin : :destination] }.compact
    end
  end

  def day_of(move, place, today)
    return move[:delivery_on] if place == 'destination'

    # Inside a pickup window that has already begun, today is the day.
    move[:ends_on] && today.between?(move[:starts_on], move[:ends_on]) ? today : move[:starts_on]
  end

  def quiet?(row)
    Redis::Alfred.get(key(row[:id], row[:place], row[:role])).present?
  end

  def key(conversation_id, place, role)
    "rotta_calendar:later:#{@account.id}:#{@user.id}:#{conversation_id}:#{role == 'fitter' ? Rotta::Calendar::Fitters.key(place) : place}"
  end
end
