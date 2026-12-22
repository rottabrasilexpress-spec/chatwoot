require 'json'
require 'net/http'

class GlobalAiAssistant::OpenRouterClient
  MODEL = GlobalAiAssistant::ProviderConfig::MODEL
  DEFAULT_ENDPOINT = 'https://openrouter.ai/api/v1/chat/completions'.freeze
  MAX_TOKENS = 2000
  DEFAULT_TIMEOUT_SECONDS = 40

  class TimeoutError < StandardError; end

  # reasoning: structured extractions pass { enabled: false }; with reasoning on,
  # the model may spend the budget thinking and return no JSON.
  # model/max_tokens: the contract check thinks deeply on a stronger model and
  # needs room for the reasoning before the JSON; everything else keeps these.
  def initialize(api_key:, api_base:, timeout: DEFAULT_TIMEOUT_SECONDS, reasoning: { effort: 'low' }, model: MODEL,
                 max_tokens: MAX_TOKENS)
    @api_key = api_key.to_s.strip
    @endpoint = "#{api_base.to_s.chomp('/')}/chat/completions"
    @timeout = timeout
    @reasoning = reasoning
    @model = model
    @max_tokens = max_tokens
  end

  def call(messages)
    raise ArgumentError, 'A credencial DeepSeek/OpenRouter da IA global não está configurada.' if @api_key.blank?

    response = HTTParty.post(
      @endpoint.presence || DEFAULT_ENDPOINT,
      headers: {
        'Accept' => 'application/json',
        'Content-Type' => 'application/json',
        'Authorization' => "Bearer #{@api_key}",
        'HTTP-Referer' => ENV.fetch('FRONTEND_URL', 'https://atendimento.via-cargo.com'),
        'X-Title' => 'Chatwoot Rotta Global AI'
      },
      body: {
        models: [@model, GlobalAiAssistant::ProviderConfig::FALLBACK_MODEL].uniq,
        temperature: 0.1,
        max_tokens: @max_tokens,
        reasoning: @reasoning,
        messages: messages
      }.to_json,
      timeout: @timeout
    )

    payload = response.parsed_response
    return payload.dig('choices', 0, 'message', 'content').to_s if response.success? && payload.is_a?(Hash)

    raise "OpenRouter respondeu HTTP #{response.code}: #{error_message(payload)}"
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, Timeout::Error => e
    raise TimeoutError, 'A leitura da conversa excedeu o limite seguro.' if e.is_a?(Net::OpenTimeout) || e.is_a?(Net::ReadTimeout) || e.is_a?(Timeout::Error)

    raise "Falha de rede no OpenRouter: #{e.message}"
  end

  private

  def error_message(payload)
    message = payload.is_a?(Hash) ? payload.dig('error', 'message') : nil
    message.to_s.strip.presence || 'resposta sem detalhes'
  end
end
