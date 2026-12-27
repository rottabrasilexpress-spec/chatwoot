# Cubagem do ultimo orcamento da calculadora para um contato. A calculadora
# guarda os orcamentos no banco do n8n; o chat pergunta por um webhook do n8n
# protegido pela mesma chave do painel de follow-up, sem acesso direto ao banco.
module RottaHub
  class QuoteCubage
    URL = 'https://saas.via-cargo.com/webhook/rotta-chatwoot-quote-cubage-v1'.freeze
    CACHE_TTL = 2.minutes

    def initialize(contact)
      @contact = contact
    end

    def call
      phone = @contact.phone_number.to_s.gsub(/\D/, '')
      return { 'found' => false, 'reason' => 'no_phone' } if phone.length < 10

      quote = Rails.cache.fetch("rotta:quote_cubage:#{phone}", expires_in: CACHE_TTL, skip_nil: true) { fetch(phone) }
      previous_move?(quote) ? { 'found' => false, 'reason' => 'previous_move' } : quote
    end

    private

    # A quote made before the client's new move is about the other one.
    def previous_move?(quote)
      since = quote && NewMove.since(@contact)
      since.present? && quote['updated_at'].present? && Time.zone.parse(quote['updated_at'].to_s) < since
    rescue ArgumentError
      false
    end

    def fetch(phone)
      response = HTTParty.post(URL, headers: RottaFollowUp::AdminClient.headers, body: { phone: phone }.to_json, timeout: 12)
      body = JSON.parse(response.body.to_s)
      return nil unless response.code.to_i == 200 && body.is_a?(Hash) && body['ok'] == true

      body.slice('found', 'code', 'status', 'updated_at', 'cubage', 'vehicle', 'item_cubage', 'items',
                 'priced_cubage', 'km', 'with_services', 'transport_only')
    rescue StandardError => e
      Rails.logger.warn("[rotta] cubagem do orcamento indisponivel: #{e.class}")
      nil
    end
  end
end
