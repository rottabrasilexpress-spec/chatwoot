require 'json'

# HTTP client for the Rotta hub integration API
# (hub-completo: app/api/integrations/chatwoot/*). The hub authenticates the
# Chatwoot with the shared ROTTA_HUB_SECRET; phones always travel in the JSON
# body so they never reach access logs.
module RottaHub
  class Client
    # details: what else the hub answered (a code, the review of a document).
    class Error < StandardError
      attr_reader :details

      def initialize(message = nil, details: {})
        super(message)
        @details = details
      end
    end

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

    def cancel(envelope_id:, agent:)
      post('/api/integrations/chatwoot/cancel', envelope_id: envelope_id, agent: agent)
    end

    # "Assinou por fora": op 'mark' or 'undo'. ClickSign is not called.
    def outside_signature(payload)
      post('/api/integrations/chatwoot/outside-signature', payload.compact)
    end

    # An expired document again, with a new link. check: only tells whether it may.
    def resend_document(envelope_id:, contact_phone:, agent:, check: false)
      post('/api/integrations/chatwoot/resend', envelope_id: envelope_id, contact_phone: contact_phone, agent: agent, check: check)
    end

    # [pdf_bytes, file_name] of a trail document ("original" or "signed").
    def download(envelope_id:, kind:)
      raise Error, 'Integração com o hub não configurada.' unless self.class.configured?

      response = @connection.run_request(
        :post, "#{self.class.base_url}/api/integrations/chatwoot/download",
        JSON.generate(envelope_id: envelope_id, kind: kind), headers.merge('Accept' => 'application/pdf, application/json')
      )
      unless response.success? && response.headers['content-type'].to_s.include?('application/pdf')
        message = (JSON.parse(response.body.presence || '{}')['error'] rescue nil)
        raise Error, message.presence || "Hub respondeu HTTP #{response.status}."
      end

      name = response.headers['content-disposition'].to_s[/filename="?([^";]+)"?/, 1].presence || 'documento.pdf'
      [response.body, name]
    rescue Faraday::Error => e
      raise Error, "Hub indisponível (#{e.class.name.demodulize})."
    end

    def create_draft(payload)
      post('/api/integrations/chatwoot/drafts', payload)
    end

    # Contract, inventory and service order made from the chat (DocumentDesk).
    def document(payload)
      post('/api/integrations/chatwoot/documents', payload)
    end

    # One driver document (CNH, CRLV or ANTT) from the inventory pop-up.
    def read_driver_document(payload)
      post('/api/integrations/chatwoot/driver-documents', payload)
    end

    def create_inventory_draft(payload)
      post('/api/integrations/chatwoot/inventory-drafts', payload)
    end

    # The driver linked to one freight, for the inventory pop-up.
    def freight_driver(freight_id)
      request(:get, "/api/integrations/chatwoot/freight-driver?freight_id=#{ERB::Util.url_encode(freight_id)}", nil)
    end

    # Takes the driver off this freight only; his registration stays.
    def unlink_freight_driver(freight_id)
      request(:delete, '/api/integrations/chatwoot/freight-driver', { freight_id: freight_id })
    end

    # The parcels and the costs of one freight ({ payments, costs, ... }).
    def payments(freight_id)
      post('/api/integrations/chatwoot/payments', freight_id: freight_id)
    end

    def set_payment(freight_id:, stage:, paid:, agent:, paid_at: nil, source: nil)
      post('/api/integrations/chatwoot/payments',
           { freight_id: freight_id, stage: stage, paid: paid, paid_at: paid_at, agent: agent, source: source }.compact)
    end

    def set_cost(freight_id:, cost:, paid:, agent:)
      post('/api/integrations/chatwoot/payments', freight_id: freight_id, cost: cost, paid: paid, agent: agent)
    end

    # Another total for the freight, with the parcels already shared.
    def set_total(freight_id:, value:, from:, amounts:, agent:, reason: nil)
      post('/api/integrations/chatwoot/payments',
           { freight_id: freight_id, total: { value: value, from: from, amounts: amounts }, agent: agent, reason: reason }.compact)
    end

    private

    def post(path, body)
      request(:post, path, body)
    end

    def request(method, path, body)
      raise Error, 'Integração com o hub não configurada.' unless self.class.configured?

      response = @connection.run_request(method, "#{self.class.base_url}#{path}", body && JSON.generate(body), headers)
      payload = JSON.parse(response.body.presence || '{}')
      unless response.success?
        raise Error.new(payload['error'].presence || "Hub respondeu HTTP #{response.status}.", details: payload.slice('code', 'review').merge('http_status' => response.status))
      end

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
