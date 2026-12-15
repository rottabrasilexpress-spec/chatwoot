require 'json'

# HTTP client for the Rotta hub integration API
# (hub-completo: app/api/integrations/chatwoot/*). The hub authenticates the
# Chatwoot with the shared ROTTA_HUB_SECRET; phones always travel in the JSON
# body so they never reach access logs.
module RottaHub
  class Client
    class Error < StandardError; end

    OPEN_TIMEOUT_SECONDS = 3
    READ_TIMEOUT_SECONDS = 25
    # Reading a driver document runs OCR and, when needed, a second pass.
    DOCUMENT_READ_TIMEOUT_SECONDS = 125

    def self.base_url
      ENV.fetch('ROTTA_HUB_URL', '').to_s.chomp('/')
    end

    def self.configured?
      base_url.start_with?('https://') && ENV.fetch('ROTTA_HUB_SECRET', '').to_s.bytesize >= 32
    end

    def initialize(connection: nil, timeout: READ_TIMEOUT_SECONDS)
      @connection = connection || Faraday.new do |faraday|
        faraday.options.open_timeout = OPEN_TIMEOUT_SECONDS
        faraday.options.timeout = timeout
      end
    end

    # { 'generated_at' => iso8601, 'phones' => { key => [freight, ...] } }
    def trails(phone_keys)
      post('/api/integrations/chatwoot/trails', phones: phone_keys)
    end

    def all_trails
      post('/api/integrations/chatwoot/trails', scope: 'all')
    end

    def remind(envelope_id:, agent:)
      post('/api/integrations/chatwoot/remind', envelope_id: envelope_id, agent: agent)
    end

    def create_draft(payload)
      post('/api/integrations/chatwoot/drafts', payload)
    end

    # One driver document (CNH, CRLV or ANTT) from the inventory pop-up.
    def read_driver_document(payload)
      post('/api/integrations/chatwoot/driver-documents', payload)
    end

    def create_inventory_draft(payload)
      post('/api/integrations/chatwoot/inventory-drafts', payload)
    end

    private

    def post(path, body)
      raise Error, 'Integração com o hub não configurada.' unless self.class.configured?

      response = @connection.post("#{self.class.base_url}#{path}", JSON.generate(body), headers)
      payload = JSON.parse(response.body.presence || '{}')
      raise Error, payload['error'].presence || "Hub respondeu HTTP #{response.status}." unless response.success?

      payload
    rescue Faraday::Error, JSON::ParserError => e
      raise Error, "Hub indisponível (#{e.class.name.demodulize})."
    end

    def headers
      {
        'Content-Type' => 'application/json',
        'Accept' => 'application/json',
        'Authorization' => "Bearer #{ENV.fetch('ROTTA_HUB_SECRET')}"
      }
    end
  end
end
