require 'json'

# What the team reports from the chat ("Relatar problema"): the text in a table
# and the photos and videos in a private folder of the Supabase project
# "rotta-calendario". Nothing of it stays on this server: the browser sends the
# files straight to Supabase, with a link that only serves for that file.
class Rotta::Reports::Store
  class Error < StandardError; end

  TABLE = 'chat_reports'.freeze
  FOLDER = 'relatos'.freeze
  FIELDS = %w[id number created_at updated_at user_id user_name kind message context files status verdict answer answered_at answer_seen_at].join(',').freeze
  OPEN_TIMEOUT_SECONDS = 3
  READ_TIMEOUT_SECONDS = 8
  LINK_SECONDS = 2.hours.to_i

  def self.configured?
    Rotta::Calendar::Store.configured?
  end

  def initialize(connection: nil)
    @connection = connection || Faraday.new do |faraday|
      faraday.options.open_timeout = OPEN_TIMEOUT_SECONDS
      faraday.options.timeout = READ_TIMEOUT_SECONDS
    end
  end

  # The newest first. Without user_id, everybody's.
  def list(account_id, user_id: nil, limit: 60)
    who = user_id ? "&user_id=eq.#{Integer(user_id)}" : ''
    table(:get, "select=#{FIELDS}&account_id=eq.#{Integer(account_id)}#{who}&order=number.desc&limit=#{Integer(limit)}")
  end

  def find(account_id, id)
    table(:get, "select=#{FIELDS}&account_id=eq.#{Integer(account_id)}&id=eq.#{uuid(id)}").first
  end

  def create(row)
    table(:post, "select=#{FIELDS}", body: row, prefer: 'return=representation').first
  end

  def update(id, fields)
    table(:patch, "id=eq.#{uuid(id)}&select=#{FIELDS}", body: fields.merge(updated_at: Time.current.iso8601), prefer: 'return=representation').first
  end

  def unseen_answers(account_id, user_id)
    table(:get, "select=id&account_id=eq.#{Integer(account_id)}&user_id=eq.#{Integer(user_id)}&answered_at=not.is.null&answer_seen_at=is.null&limit=20").size
  end

  # What the team sent and is still new, without who is asking.
  def waiting(account_id, user_id)
    table(:get, "select=id&account_id=eq.#{Integer(account_id)}&user_id=neq.#{Integer(user_id)}&status=eq.new&limit=50").size
  end

  def see_answers(account_id, user_id)
    table(:patch, "account_id=eq.#{Integer(account_id)}&user_id=eq.#{Integer(user_id)}&answered_at=not.is.null&answer_seen_at=is.null",
          body: { answer_seen_at: Time.current.iso8601 }, prefer: 'return=minimal')
  end

  # Finished before that moment and still with files kept.
  def with_old_files(statuses, before)
    table(:get, "select=id,files&status=in.(#{statuses.join(',')})&updated_at=lt.#{before.utc.strftime('%Y-%m-%dT%H:%M:%SZ')}&files=neq.[]&limit=20")
  end

  # Where the browser puts one file.
  def upload_link(path)
    answer = storage(:post, "object/upload/sign/#{FOLDER}/#{path}", body: {})
    link(answer.fetch('url'))
  end

  # { path => temporary link }, only for the files that are there.
  def links(paths)
    return {} if paths.empty?

    answer = storage(:post, "object/sign/#{FOLDER}", body: { expiresIn: LINK_SECONDS, paths: paths })
    answer.filter_map { |item| [item['path'], link(item['signedURL'])] if item['signedURL'].present? }.to_h
  end

  def erase(paths)
    storage(:delete, "object/#{FOLDER}", body: { prefixes: paths }) if paths.any?
  end

  private

  def link(path)
    "#{Rotta::Calendar::Store.base_url}/storage/v1#{path}"
  end

  def uuid(value)
    value.to_s[/\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/] || raise(Error, 'Relato não encontrado.')
  end

  def table(verb, query, body: nil, prefer: nil)
    call(verb, "rest/v1/#{TABLE}?#{query}", body, prefer)
  end

  def storage(verb, path, body:)
    call(verb, "storage/v1/#{path}", body)
  end

  def call(verb, path, body, prefer = nil)
    raise Error, 'O banco dos relatos não está configurado.' unless self.class.configured?

    response = @connection.run_request(verb, "#{Rotta::Calendar::Store.base_url}/#{path}", body && JSON.generate(body), headers(prefer))
    unless response.success?
      Rails.logger.warn("[Rotta::Reports] #{verb} #{path.split('?').first} HTTP #{response.status} #{response.body.to_s.first(160)}")
      raise Error, 'O banco dos relatos não respondeu bem. Tente de novo em instantes.'
    end

    response.body.present? ? JSON.parse(response.body) : []
  rescue Faraday::Error, JSON::ParserError, ArgumentError => e
    Rails.logger.warn("[Rotta::Reports] #{verb} #{path.split('?').first} #{e.class}")
    raise Error, 'O banco dos relatos não respondeu agora. Tente de novo em instantes.'
  end

  # Supabase answers in gzip and Faraday hands it over as it came: ask for text.
  def headers(prefer)
    secret = Rotta::Calendar::Store.secret
    { 'apikey' => secret, 'Authorization' => "Bearer #{secret}", 'Content-Type' => 'application/json',
      'Accept-Encoding' => 'identity', 'Prefer' => prefer }.compact
  end
end
