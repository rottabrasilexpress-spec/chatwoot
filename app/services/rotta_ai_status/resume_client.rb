require 'json'
require 'openssl'
require 'uri'

module RottaAiStatus
  # Asks n8n to take the assistant off pause for a client and answer what the
  # client wrote (workflow "ROTTA — Retomar IA após arquivado"). Signed like
  # the status lookup, with the same secret.
  class ResumeClient
    INSTANCE = 'rotta'.freeze
    PURPOSE = 'rotta-archive-resume'.freeze
    OPEN_TIMEOUT_SECONDS = 5
    READ_TIMEOUT_SECONDS = 30
    MIN_SECRET_LENGTH = 32
    MAX_TEXT_CHARS = 3000

    class Error < StandardError; end

    def self.default_url
      ENV['ROTTA_AI_RESUME_WEBHOOK_URL'].presence ||
        ENV['ROTTA_AI_STATUS_WEBHOOK_URL'].to_s.sub('ai-status-read-v1', 'ai-archive-resume-v1').presence
    end

    def initialize(url: self.class.default_url, secret: ENV['ROTTA_AI_STATUS_HMAC_SECRET'], connection: nil)
      @url = url
      @secret = secret
      @connection = connection || build_connection
    end

    def configured?
      return false if @secret.blank? || @secret.bytesize < MIN_SECRET_LENGTH

      uri = URI.parse(@url.to_s)
      uri.is_a?(URI::HTTPS) && uri.host.present? && uri.path.include?('ai-archive-resume')
    rescue URI::InvalidURIError
      false
    end

    # Returns the parsed answer of n8n; raises Error when it did not resume.
    def resume(conversation_id:, remote_jid:, text:)
      raise Error, 'Retomada da IA não configurada' unless configured?

      text = text.to_s.first(MAX_TEXT_CHARS)
      timestamp = Time.current.to_i.to_s
      body = JSON.generate(instance: INSTANCE, conversation_id: conversation_id.to_s, remote_jid: remote_jid, text: text)
      response = @connection.post(@url, body, headers(timestamp, conversation_id.to_s, remote_jid, text))
      raise Error, "n8n respondeu HTTP #{response.status}" unless response.success?

      payload = JSON.parse(response.body.to_s)
      raise Error, "n8n não retomou: #{payload['error'] || payload['status']}" unless payload.is_a?(Hash) && payload['ok'] == true

      payload
    rescue Faraday::Error, JSON::ParserError, URI::InvalidURIError => e
      raise Error, "Falha ao chamar o n8n (#{e.class})"
    end

    private

    def build_connection
      Faraday.new do |faraday|
        faraday.options.open_timeout = OPEN_TIMEOUT_SECONDS
        faraday.options.timeout = READ_TIMEOUT_SECONDS
      end
    end

    def headers(timestamp, conversation_id, remote_jid, text)
      canonical = [timestamp, PURPOSE, conversation_id, remote_jid, text].join("\n")
      signature = OpenSSL::HMAC.hexdigest('SHA256', @secret, canonical)

      {
        'Content-Type' => 'application/json',
        'Accept' => 'application/json',
        'X-Rotta-Status-Timestamp' => timestamp,
        'X-Rotta-Status-Signature' => "sha256=#{signature}"
      }
    end
  end
end
