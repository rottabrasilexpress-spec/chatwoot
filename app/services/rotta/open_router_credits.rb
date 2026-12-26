# How much credit is left on OpenRouter, which pays for every AI of the chat,
# the calculator and the assistant. When it ends, all of them stop.
#
# One reading is shared by everybody for FRESH_FOR, however many screens are
# open. Each day keeps its last reading, so the pace (spent today, average per
# day, days left) comes from real use. The colour follows the days left: the
# same US$ 15 is plenty in a slow week and little in a busy one.
class Rotta::OpenRouterCredits
  ENDPOINT = 'https://openrouter.ai/api/v1/credits'.freeze
  FRESH_FOR = 4.minutes
  # "Atualizar" reads again, but two clicks in a row are one reading.
  FORCE_GAP = 10.seconds
  TIMEOUT = 10
  LAST_KEY = 'rotta:openrouter_credits:last'.freeze
  DAYS_KEY = 'rotta:openrouter_credits:days'.freeze
  LOCK_KEY = 'rotta:openrouter_credits:lock'.freeze
  KEPT_DAYS = 15
  AVERAGE_WINDOW = 7.days
  # Used until there is a full day of readings (measured on 23/12/2026).
  DEFAULT_PER_DAY = 4.0
  LOW_DAYS = 3
  MEDIUM_DAYS = 7
  ZONE = 'America/Sao_Paulo'.freeze
  # 100% is two weeks of use or more.
  FULL_DAYS = 14
  # Only Kelvin reads amounts: everybody else gets the percentage.
  OWNER_ID = 1
  AMOUNTS = %i[remaining spent_today daily_average].freeze

  def self.for_user(credits, user)
    user&.id == OWNER_ID ? credits : credits.except(*AMOUNTS)
  end

  class Error < StandardError; end

  def initialize(http_client: HTTParty)
    @http_client = http_client
  end

  # A failure keeps showing the last reading, marked as such: an old number
  # with its time says more than an empty space.
  def call(force: false)
    saved = read(LAST_KEY)
    return present(saved) if saved && age(saved) < (force ? FORCE_GAP : FRESH_FOR)
    return present(saved) if saved && !Redis::Alfred.set(LOCK_KEY, '1', nx: true, ex: TIMEOUT + 2)

    begin
      present(fetch_and_save)
    rescue Error => e
      raise if saved.nil?

      present(saved).merge(error: e.message)
    ensure
      Redis::Alfred.delete(LOCK_KEY)
    end
  end

  private

  def fetch_and_save
    key = ENV['OPENROUTER_API_KEY'].to_s.strip
    raise Error, 'A chave da OpenRouter não está configurada no servidor.' if key.blank?

    response = @http_client.get(ENDPOINT, headers: { 'Authorization' => "Bearer #{key}", 'Accept' => 'application/json' }, timeout: TIMEOUT)
    raise Error, 'A OpenRouter não liberou a consulta do saldo para esta chave.' if [401, 403].include?(response.code)
    raise Error, "A OpenRouter respondeu com erro #{response.code}." unless response.success?

    reading = parse(response.parsed_response)
    Redis::Alfred.set(LAST_KEY, reading.to_json, ex: 30.days.to_i)
    save_day(reading)
    reading
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, Timeout::Error, SystemCallError, OpenSSL::SSL::SSLError
    raise Error, 'A OpenRouter não respondeu a tempo.'
  end

  def parse(body)
    body = JSON.parse(body) if body.is_a?(String)
    data = body.fetch('data')
    { 'credits' => Float(data.fetch('total_credits')), 'usage' => Float(data.fetch('total_usage')), 'at' => Time.current.iso8601 }
  rescue JSON::ParserError, KeyError, NoMethodError, TypeError, ArgumentError
    raise Error, 'A OpenRouter respondeu sem o saldo.'
  end

  # { "2026-12-23" => { "first" => [usage, time], "last" => [usage, time] } }
  def save_day(reading)
    days = read(DAYS_KEY) || {}
    point = [reading['usage'], reading['at']]
    today = day_of(reading['at'])
    days[today] = { 'first' => days.dig(today, 'first') || point, 'last' => point }
    Redis::Alfred.set(DAYS_KEY, days.sort.last(KEPT_DAYS).to_h.to_json, ex: 60.days.to_i)
  end

  def present(reading)
    remaining = [reading['credits'] - reading['usage'], 0].max.round(2)
    average = daily_average(reading)
    days_left = remaining / (average || DEFAULT_PER_DAY)
    {
      remaining: remaining,
      spent_today: spent_today(reading),
      daily_average: average&.round(2),
      days_left: days_left.round(1),
      percent: percent_for(remaining, days_left),
      level: level_for(days_left),
      updated_at: reading['at']
    }
  end

  # Something left is never 0%.
  def percent_for(remaining, days_left)
    return 0 unless remaining.positive?

    (days_left / FULL_DAYS * 100).round.clamp(1, 100)
  end

  def level_for(days_left)
    return 'low' if days_left < LOW_DAYS

    days_left < MEDIUM_DAYS ? 'medium' : 'good'
  end

  # Since the last reading before today, or since today's first one.
  def spent_today(reading)
    days = read(DAYS_KEY) || {}
    today = day_of(reading['at'])
    before = days.select { |day, _| day < today }.max_by(&:first)
    start = before ? before.last['last'] : days.dig(today, 'first')
    start && [reading['usage'] - start.first, 0].max.round(2)
  end

  # nil until there is a full day of use to measure.
  def daily_average(reading)
    now = Time.zone.parse(reading['at'])
    first = (read(DAYS_KEY) || {}).sort.map { |_, day| day['first'] }.find { |_, at| Time.zone.parse(at) >= now - AVERAGE_WINDOW }
    return if first.nil?

    elapsed = (now - Time.zone.parse(first.last)) / 1.day
    spent = reading['usage'] - first.first
    spent / elapsed if elapsed >= 1 && spent.positive?
  end

  def day_of(time)
    Time.zone.parse(time).in_time_zone(ZONE).to_date.iso8601
  end

  def age(reading)
    Time.current - Time.zone.parse(reading['at'])
  end

  def read(key)
    value = Redis::Alfred.get(key)
    value && JSON.parse(value)
  rescue JSON::ParserError
    nil
  end
end
