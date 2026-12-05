# Speech-to-text through OpenRouter's OpenAI-compatible transcription
# endpoint, using the installation's existing OPENROUTER_API_KEY.
#
# Whisper large v3 turbo is the cheapest model there that handles Brazilian
# Portuguese well and accepts WhatsApp voice notes (ogg/opus) and browser
# dictation (webm/opus) as they are. One fallback model is tried when the
# first one fails for a reason other than the key.
class Rotta::OpenRouterTranscriber
  ENDPOINT = 'https://openrouter.ai/api/v1/audio/transcriptions'.freeze
  MODELS = %w[openai/whisper-large-v3-turbo openai/gpt-4o-mini-transcribe].freeze
  BYTE_LIMIT = 25_000_000
  TIMEOUT = 60

  class Error < StandardError; end
  class KeyRejectedError < Error; end

  def self.available?
    api_key.present?
  end

  def self.api_key
    ENV['OPENROUTER_API_KEY'].to_s.strip.presence
  end

  def initialize(http_client: HTTParty)
    @http_client = http_client
  end

  # file: an IO with the audio; filename keeps the extension the provider
  # uses to detect the format.
  def transcribe(file:, filename:, language: 'pt', prompt: nil)
    raise Error, 'OPENROUTER_API_KEY ausente' unless self.class.available?

    last_error = nil
    MODELS.each do |model|
      file.rewind if file.respond_to?(:rewind)
      return request(model, file, filename, language, prompt)
    rescue KeyRejectedError
      raise
    rescue Error => e
      last_error = e
      Rails.logger.warn("[RottaTranscription] #{model} falhou: #{e.message}")
    end
    raise last_error
  end

  private

  def request(model, file, filename, language, prompt)
    body = { file: UploadIO.new(file, filename), model: model, temperature: '0' }
    body[:language] = language if language.present?
    body[:prompt] = prompt if prompt.present?

    response = @http_client.post(
      ENDPOINT,
      multipart: true,
      headers: {
        'Authorization' => "Bearer #{self.class.api_key}",
        'HTTP-Referer' => ENV.fetch('FRONTEND_URL', 'https://atendimento.via-cargo.com'),
        'X-Title' => 'Chatwoot Rotta Transcription'
      },
      body: body,
      timeout: TIMEOUT
    )
    parse(response)
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, Timeout::Error, Errno::ECONNRESET => e
    raise Error, "Falha de rede no OpenRouter: #{e.class}"
  end

  def parse(response)
    raise KeyRejectedError, 'OpenRouter recusou a chave' if [401, 403].include?(response.code)
    raise Error, "OpenRouter respondeu HTTP #{response.code}" unless response.success?

    payload = response.parsed_response
    payload = JSON.parse(payload) if payload.is_a?(String)
    raise Error, 'Resposta sem texto' unless payload.is_a?(Hash)

    payload['text'].to_s.strip
  rescue JSON::ParserError
    raise Error, 'Resposta inválida do OpenRouter'
  end

  # Gives HTTParty's multipart builder a filename (and therefore an
  # extension) even for Rack tempfiles whose path has a random name.
  class UploadIO < SimpleDelegator
    attr_reader :original_filename

    def initialize(io, filename)
      super(io)
      @original_filename = filename
    end

    def path
      original_filename
    end
  end
end
