require 'json'

# Where the calendar keeps its own record: the Supabase project
# "rotta-calendario", away from the chat's database and from the hub's. One row
# per closed conversation. version makes two people saving at once safe: the
# second one reads again before saving.
class Rotta::Calendar::Store
  class Error < StandardError; end
  # Somebody else saved this row first.
  class Conflict < Error; end

  TABLE = 'calendar_plans'.freeze
  FIELDS = 'conversation_id,helpers,date_log,watch,version'.freeze
  OPEN_TIMEOUT_SECONDS = 2
  READ_TIMEOUT_SECONDS = 4
  IDS_PER_CALL = 200
  PAGE = 1000

  def self.base_url
    ENV.fetch('ROTTA_CALENDAR_DB_URL', '').to_s.strip.chomp('/')
  end

  def self.secret
    ENV.fetch('ROTTA_CALENDAR_DB_KEY', '').to_s.strip
  end

  def self.configured?
    base_url.match?(%r{\Ahttps://[a-z0-9]+\.supabase\.co\z}) && secret.length >= 30
  end

  def initialize(connection: nil)
    @connection = connection || Faraday.new do |faraday|
      faraday.options.open_timeout = OPEN_TIMEOUT_SECONDS
      faraday.options.timeout = READ_TIMEOUT_SECONDS
    end
  end

  # { conversation_id => row }, only the ones that exist.
  def rows(ids)
    ids.each_slice(IDS_PER_CALL).flat_map do |slice|
      call(:get, "select=#{FIELDS}&conversation_id=in.(#{slice.map { |id| Integer(id) }.join(',')})", retries: 1)
    end.index_by { |row| row['conversation_id'] }
  end

  def ids
    found = []
    loop do
      page = call(:get, "select=conversation_id&order=conversation_id&limit=#{PAGE}&offset=#{found.size}", retries: 1)
      found.concat(page.pluck('conversation_id'))
      return found if page.size < PAGE
    end
  end

  # A row that is already there stays as it is, unless overwrite.
  def insert(rows, overwrite: false)
    resolution = overwrite ? 'merge-duplicates' : 'ignore-duplicates'
    call(:post, 'on_conflict=conversation_id', body: rows, prefer: "resolution=#{resolution},return=minimal", retries: 1)
  end

  # Returns the row as saved.
  def update(conversation_id, version, fields)
    saved = call(:patch, "conversation_id=eq.#{Integer(conversation_id)}&version=eq.#{Integer(version)}&select=#{FIELDS}",
                 body: fields.merge(version: version + 1, updated_at: Time.current.iso8601), prefer: 'return=representation')
    saved.first || raise(Conflict, 'O registro mudou enquanto era salvo.')
  end

  def delete(ids)
    ids.each_slice(IDS_PER_CALL) do |slice|
      call(:delete, "conversation_id=in.(#{slice.map { |id| Integer(id) }.join(',')})", prefer: 'return=minimal')
    end
  end

  private

  def call(verb, query, body: nil, prefer: nil, retries: 0)
    raise Error, 'Banco do Calendário não configurado.' unless self.class.configured?

    response = @connection.run_request(verb, "#{self.class.base_url}/rest/v1/#{TABLE}?#{query}", body && JSON.generate(body), headers(prefer))
    raise Error, "O banco do Calendário respondeu HTTP #{response.status}." unless response.success?

    response.body.present? ? JSON.parse(response.body) : []
  rescue Faraday::TimeoutError
    # Not again: somebody is waiting for the screen.
    raise Error, 'O banco do Calendário demorou demais.'
  rescue Faraday::Error, JSON::ParserError, ArgumentError, Error => e
    (retries -= 1) >= 0 ? retry : raise(Error, e.is_a?(Error) ? e.message : "Banco do Calendário indisponível (#{e.class.name.demodulize}).")
  end

  # The new keys ("sb_secret_…") go only in apikey; the old ones are tokens too.
  # Supabase answers in gzip and Faraday hands it over as it came: ask for text.
  def headers(prefer)
    secret = self.class.secret
    { 'apikey' => secret, 'Authorization' => ("Bearer #{secret}" unless secret.start_with?('sb_')),
      'Content-Type' => 'application/json', 'Accept-Encoding' => 'identity', 'Prefer' => prefer }.compact
  end
end
