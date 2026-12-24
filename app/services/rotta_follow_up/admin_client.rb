module RottaFollowUp
  class AdminClient
    ADMIN_URL = 'https://saas.via-cargo.com/webhook/rotta-chatwoot-followup-admin-v1'.freeze
    # Shared secret checked by the n8n webhook (Header Auth credential). The
    # header is only sent when the variable is configured, so the rollout can
    # happen before n8n starts requiring it.
    TOKEN_HEADER = 'X-Rotta-Admin-Token'.freeze
    TOKEN_ENV = 'ROTTA_FOLLOW_UP_ADMIN_TOKEN'.freeze

    Response = Struct.new(:status, :body, keyword_init: true) do
      def success?
        status.to_i.between?(200, 299) && body.is_a?(Hash) && body['ok'] != false
      end
    end

    # Callers pass bare keys (request(action: 'list')): a keyword argument here
    # would turn every one of them into an ArgumentError.
    def self.request(payload)
      post(ADMIN_URL, payload)
    end

    def self.post(url, payload)
      response = HTTParty.post(
        url,
        headers: headers,
        body: payload.to_h.stringify_keys.to_json,
        timeout: 20
      )

      Response.new(status: response.code.to_i, body: JSON.parse(response.body))
    rescue JSON::ParserError => e
      raise InvalidResponse, 'A resposta do painel de follow-up não era JSON válido.', cause: e
    rescue StandardError => e
      raise RequestError, 'Não foi possível comunicar com o painel de follow-up.', cause: e
    end

    def self.headers
      base = { 'Accept' => 'application/json', 'Content-Type' => 'application/json' }
      token = ENV[TOKEN_ENV].to_s.strip
      token.empty? ? base : base.merge(TOKEN_HEADER => token)
    end

    class Error < StandardError; end
    class InvalidResponse < Error; end
    class RequestError < Error; end
  end
end
