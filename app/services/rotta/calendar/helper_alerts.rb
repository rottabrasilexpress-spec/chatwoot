# "Os ajudantes já foram contratados?": the question the team gets while the
# pickup or the delivery is close and nobody has confirmed the helpers yet.
# "Já contratei" answers for everybody; "Ainda não" only quiets it for the
# person who clicked, and it comes back sooner the closer the day is.
class Rotta::Calendar::HelperAlerts
  DAYS_AHEAD = 5
  KINDS = { 'origin' => 'pickup', 'destination' => 'delivery' }.freeze
  LIMIT = 30

  def initialize(account, user)
    @account = account
    @user = user
  end

  # rows: what this person is asked now. waiting: how many are still open.
  def call
    today = RottaPickup.today
    open = Rotta::Calendar::Moves.new(@account, @user).between(today, today + DAYS_AHEAD).flat_map { |move| rows_of(move, today) }
    open = open.sort_by { |row| [row[:day], row[:kind] == 'pickup' ? 0 : 1, row[:name].to_s] }
    { waiting: open.size, rows: open.reject { |row| quiet?(row) }.first(LIMIT) }
  end

  def later!(items)
    items.first(LIMIT).each do |item|
      next unless RottaMovePlan::PLACES.include?(item[:place])

      Redis::Alfred.set(key(item[:id].to_i, item[:place]), '1', ex: self.class.pause_for(item[:days].to_i).to_i)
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
    RottaMovePlan::PLACES.filter_map do |place|
      helper = move[:helpers][place]
      day = day_of(move, place, today)
      next unless helper[:status] == 'pending' && day && day.between?(today, today + DAYS_AHEAD) && !move[:done][KINDS[place].to_sym]

      { id: move[:id], contact_id: move[:contact_id], name: move[:name], photo: move[:photo], place: place, kind: KINDS[place], count: helper[:count],
        day: day, days: (day - today).to_i, city: move[place == 'origin' ? :origin : :destination] }
    end
  end

  def day_of(move, place, today)
    return move[:delivery_on] if place == 'destination'

    # Inside a pickup window that has already begun, today is the day.
    move[:ends_on] && today.between?(move[:starts_on], move[:ends_on]) ? today : move[:starts_on]
  end

  def quiet?(row)
    Redis::Alfred.get(key(row[:id], row[:place])).present?
  end

  def key(conversation_id, place)
    "rotta_calendar:later:#{@account.id}:#{@user.id}:#{conversation_id}:#{place}"
  end
end
