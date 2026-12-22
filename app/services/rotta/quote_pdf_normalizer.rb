# Reescreve um orçamento colado fora do padrão (texto solto, editado à mão)
# no formato da calculadora, para a aba PDF do RottaWoot montar o arquivo.
#
# A IA só reorganiza: todo valor em R$ da resposta precisa existir no texto
# original, senão a resposta é recusada.
class Rotta::QuotePdfNormalizer
  ENDPOINT = 'https://openrouter.ai/api/v1/chat/completions'.freeze
  MODELS = %w[deepseek/deepseek-v4.1-flash-1214 google/gemini-3.1-flash-lite].freeze
  MAX_INPUT = 12_000
  MAX_TOKENS = 4000
  TIMEOUT_SECONDS = 50

  class Error < StandardError; end
  class InventedValueError < Error; end

  PROMPT = <<~PROMPT.freeze
    Você organiza orçamentos de mudança da Rotta Brasil Express para virar PDF.
    Recebe um texto solto (anotação, conversa ou orçamento editado à mão) e devolve o MESMO orçamento no formato abaixo.

    Regras:
    - Use só fatos do texto. Nunca invente nome, cidade, endereço, data, valor, quantidade, item ou serviço.
    - Copie os valores exatamente, no formato R$ 1.234,56. "6.300 reais" vira R$ 6.300,00; "6 mil" vira R$ 6.000,00.
    - Omita a linha de um dado que o texto não traz (por exemplo, sem nome do cliente não escreva a linha CLIENTE).
    - Paradas no caminho viram linhas "📍 PARADA 1:", "📍 PARADA 2:" entre ORIGEM e DESTINO.
    - Com um valor com serviços e outro sem, use OPÇÃO 1: TRANSPORTE + SERVIÇOS e OPÇÃO 2: SOMENTE TRANSPORTE.
      Com um só valor, use o bloco "💰 OPÇÃO DE INVESTIMENTO" + "🚚 TRANSPORTE".
    - Serviço não contratado: "❌ Não contratado". "2 ajudantes em cada ponta" = ORIGEM [2], DESTINO [2], TOTAL [4].
    - Itens: um por linha, "• [NN] Nome do item", quantidade com dois dígitos; sem quantidade, use [01].
    - Mantenha VALIDADE, ATENDIMENTO e FORMALIZAÇÃO do texto; se faltarem, use os do modelo.
    - Sem comentários.

    Modelo:
    ORÇAMENTO FINAL - ROTTA BRASIL EXPRESS
    👤 CLIENTE: Nome do cliente
    📍 ORIGEM: Cidade/UF
    📍 PARADA 1: Cidade/UF
    📍 DESTINO: Cidade/UF
    🗓️ COLETA: data ou "A combinar"
    🚚 MODALIDADE: Aproveitamento Logístico
    💰 OPÇÕES DE INVESTIMENTO
    🚚 OPÇÃO 1: TRANSPORTE + SERVIÇOS
    (Inclui: Transporte, Ajudantes (4))
    Valor: ✅ R$ 0,00
    🚚 OPÇÃO 2: SOMENTE TRANSPORTE
    (O cliente se responsabiliza por: carga e descarga)
    Valor: ✅ R$ 0,00
    💳 Parcelamos em até 12x no cartão de crédito
    SERVIÇOS
    👷 AJUDANTES: ✅ Incluso | TOTAL: [4] | ORIGEM: [2] | DESTINO: [2]
    🛠️ MONTAGEM/DESMONTAGEM: ❌ Não contratado
    INVENTÁRIO
    • [01] Item
    ⚠️ VALIDADE: Uma semana corrida (7 dias)
    ⚠️ ATENDIMENTO: conforme disponibilidade operacional
    ⚠️ FORMALIZAÇÃO CONTRATUAL: após aprovação

    Responda só JSON: {"text": "orçamento no formato acima"}
  PROMPT

  def self.available?
    ENV['OPENROUTER_API_KEY'].to_s.strip.present?
  end

  def initialize(http_client: HTTParty, api_key: ENV['OPENROUTER_API_KEY'])
    @http_client = http_client
    @api_key = api_key.to_s.strip
  end

  def call(text)
    source = text.to_s.strip.first(MAX_INPUT)
    raise Error, 'Texto vazio' if source.blank?

    normalized = parse(request(source)).strip
    raise Error, 'Resposta vazia da IA' if normalized.blank?

    ensure_known_values!(source, normalized)
    normalized
  end

  # Valores em reais que aparecem no texto, em centavos. Aceita "R$ 4.061,23",
  # "4061.23", "6.300 reais" e "6 mil".
  def self.amounts(text)
    values = text.to_s.scan(/(\d{1,3}(?:\.\d{3})+(?:,\d{1,2})?|\d+(?:[.,]\d{1,2})?)(\s*mil\b)?/i).map do |number, thousand|
      cents = to_cents(number)
      cents && thousand.present? ? cents * 1000 : cents
    end
    values.compact.to_set
  end

  def self.to_cents(number)
    digits = number.dup
    if digits.include?(',')
      digits = digits.delete('.').tr(',', '.')
    elsif digits.match?(/\.\d{3}\z/)
      digits = digits.delete('.')
    end
    (BigDecimal(digits) * 100).to_i
  rescue ArgumentError
    nil
  end

  private

  def ensure_known_values!(source, normalized)
    known = self.class.amounts(source)
    written = normalized.scan(/R\$\s*([\d.,]*\d)/).flatten.map { |number| self.class.to_cents(number) }
    invented = written.compact.reject { |cents| known.include?(cents) }
    return if invented.empty?

    raise InventedValueError, "Valores fora do texto: #{invented.map { |cents| cents / 100.0 }.join(', ')}"
  end

  def parse(content)
    json = content[/\{.*\}/m]
    raise Error, 'A IA não devolveu JSON' if json.blank?

    JSON.parse(json).fetch('text', '').to_s
  rescue JSON::ParserError => e
    raise Error, "JSON inválido da IA: #{e.message}"
  end

  def request(source)
    raise Error, 'OPENROUTER_API_KEY ausente' if @api_key.blank?

    response = @http_client.post(
      ENDPOINT,
      headers: {
        'Accept' => 'application/json',
        'Content-Type' => 'application/json',
        'Authorization' => "Bearer #{@api_key}",
        'HTTP-Referer' => ENV.fetch('FRONTEND_URL', 'https://atendimento.via-cargo.com'),
        'X-Title' => 'Chatwoot Rotta Quote PDF'
      },
      body: {
        models: MODELS,
        temperature: 0,
        max_tokens: MAX_TOKENS,
        # With reasoning on, one text in three spent the whole budget thinking
        # and came back without the JSON (22/12).
        reasoning: { enabled: false },
        response_format: { type: 'json_object' },
        messages: [
          { role: 'system', content: PROMPT },
          { role: 'user', content: source }
        ]
      }.to_json,
      timeout: TIMEOUT_SECONDS
    )

    payload = response.parsed_response
    payload = JSON.parse(payload) if payload.is_a?(String)
    unless response.success? && payload.is_a?(Hash)
      detail = payload.is_a?(Hash) ? payload.dig('error', 'message') : nil
      raise Error, "OpenRouter respondeu HTTP #{response.code} #{detail}".strip
    end

    payload.dig('choices', 0, 'message', 'content').to_s
  rescue JSON::ParserError => e
    raise Error, "Resposta inválida da OpenRouter: #{e.message}"
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, Timeout::Error, Errno::ECONNRESET => e
    raise Error, "Tempo limite da OpenRouter: #{e.class}"
  end
end
