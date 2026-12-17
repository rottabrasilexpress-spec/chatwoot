require 'json'
require 'openssl'
require 'uri'

module RottaAiStatus
  # Turns the assistant on or off for one client from the AI switch of the
  # chat (workflow "RottaWoot — Ligar/desligar IA pelo botão"). The workflow
  # writes the same pause state as the "att, Rotta" command: off is a human
  # intervention (pause for ~11 days and cancel the queued reply); on releases
  # the assistant. Signed like the status lookup, with the same secret.
  class PauseClient
    INSTANCE = 'rotta'.freeze
    PURPOSE = 'rotta-ai-pause-set'.freeze
    STATES = %w[blocked active].freeze
    OPEN_TIMEOUT_SECONDS = 3
    READ_TIMEOUT_SECONDS = 15
    MIN_SECRET_LENGTH = 32

    class Error < StandardError; end

    def self.default_url
      ENV['ROTTA_AI_PAUSE_WEBHOOK_URL'].presence ||
        ENV['ROTTA_AI_STATUS_WEBHOOK_URL'].to_s.sub('ai-status-read-v1', 'ai-pause-set-v1').presence
    end

    def initialize(url: self.class.default_url, secret: ENV['ROTTA_AI_STATUS_HMAC_SECRET'], connection: nil)
      @url = url
      @secret = secret
      @connection = connection || build_connection
    end

    def configured?
      return false if @secret.blank? || @secret.bytesize < MIN_SECRET_LENGTH

      uri = URI.parse(@url.to_s)
      uri.is_a?(URI::HTTPS) && uri.host.present? && uri.path.include?('ai-pause-set')
    rescue URI::InvalidURIError
      false
    end

    # Returns { state: 'blocked'|'active', applied: } as n8n confirmed it;
    # applied is false when the same request_id had already been applied.
    # Raises Error otherwise.
    def set(conversation_id:, remote_jid:, state:, request_id:)
      raise Error, 'Botão da IA não configurado' unless configured?
      raise Error, 'Estado inválido' unless STATES.include?(state)

      timestamp = Time.current.to_i.to_s
      fields = [conversation_id.to_s, remote_jid, state, request_id]
      body = JSON.generate(instance: INSTANCE, conversation_id: fields[0], remote_jid: remote_jid, state: state, request_id: request_id)
      response = @connection.post(@url, body, headers(timestamp, fields))
      raise Error, "n8n respondeu HTTP #{response.status}" unless response.success?

      payload = JSON.parse(response.body.to_s)
      confirmed = payload.is_a?(Hash) && payload['ok'] == true ? payload['state'] : nil
      raise Error, 'n8n não confirmou o estado' unless STATES.include?(confirmed)

      { state: confirmed, applied: payload['applied'] != false }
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

    def headers(timestamp, fields)
      canonical = [timestamp, PURPOSE, *fields].join("\n")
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
