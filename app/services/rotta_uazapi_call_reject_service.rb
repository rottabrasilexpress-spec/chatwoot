# Declines a WhatsApp call that is ringing on the Rotta number through Uazapi
# (POST /call/reject). Uazapi has no way to answer a call with audio, so
# rejecting is the only action the dashboard can take on these calls; the call
# status itself is updated by the Uazapi "call" webhook, the source of truth.
class RottaUazapiCallRejectService
  class ProviderError < StandardError; end

  DEFAULT_BASE_URL = 'https://transportadoras.uazapi.com'.freeze

  def initialize(call:)
    @call = call
  end

  def perform
    raise ProviderError, 'Esta ligação já terminou.' if @call.terminal?
    raise ProviderError, 'A integração com a Uazapi não está configurada.' if token.blank?

    response = HTTParty.post(
      "#{base_url}/call/reject",
      headers: { 'token' => token, 'Content-Type' => 'application/json', 'Accept' => 'application/json' },
      body: payload.to_json,
      timeout: 15
    )
    raise ProviderError, "A Uazapi não recusou a ligação (HTTP #{response.code})." unless response.success?

    true
  rescue ProviderError
    raise
  rescue StandardError => e
    raise ProviderError, "Não foi possível recusar a ligação agora (#{e.class})."
  end

  private

  def payload
    { id: @call.provider_call_id, number: @call.contact&.phone_number.to_s.gsub(/\D/, '') }.compact_blank
  end

  def token
    @token ||= ENV['ROTTABRASIL_UAZAPI_TOKEN'].presence || ENV['ROTTABRASIL_UAZAPI_INSTANCE_TOKEN'].presence
  end

  def base_url
    ENV.fetch('ROTTABRASIL_UAZAPI_BASE_URL', DEFAULT_BASE_URL).to_s.delete_suffix('/')
  end
end
