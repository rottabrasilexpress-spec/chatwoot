# The helpers of a move, place by place: how many the client hired with us and
# whether the team has already found them. The numbers come from the move profile.
class Rotta::Calendar::HelperCrew
  FIELDS = { 'origin' => 'helpers_origin', 'destination' => 'helpers_destination' }.freeze

  def initialize(profile, plan)
    @profile = profile.is_a?(Hash) ? profile : {}
    @hired = plan&.helpers.to_h
  end

  # count is nil when nobody said how many. More helpers than the ones already
  # found opens the question again.
  def place(key)
    count = Integer(@profile[FIELDS.fetch(key)].to_s, 10, exception: false)
    return { count: count, status: count ? 'none' : 'unknown' } unless count&.positive?

    entry = @hired[key].to_h
    return { count: count, status: 'pending' } if entry['count'].to_i < count

    { count: count, status: 'hired', by: entry['by'], at: entry['at'] }
  end

  def to_h
    FIELDS.keys.index_with { |key| place(key) }
  end
end
