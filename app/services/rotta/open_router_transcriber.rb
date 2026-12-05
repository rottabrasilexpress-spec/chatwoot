# Speech-to-text through OpenRouter's transcription endpoint, using the
# installation's existing OPENROUTER_API_KEY.
#
# Whisper large v3 turbo is the cheapest model there that handles Brazilian
# Portuguese well (about US$0.0002 per minute of audio) and accepts WhatsApp
# voice notes (ogg/opus) and browser dictation (webm/opus). One fallback model
# is tried when the first one fails for a reason other than a rejected key.
class Rotta::OpenRouterTranscriber
  ENDPOINT = 'https://openrouter.ai/api/v1/audio/transcriptions'.freeze
  MODELS = %w[openai/whisper-large-v3-turbo openai/gpt-4o-mini-transcribe].freeze
  BYTE_LIMIT = 25_000_000
  TIMEOUT = 60
  FORMAT_ALIASES = {
    'oga' => 'ogg', 'opus' => 'ogg', 'mpeg' => 'mp3', 'mpga' => 'mp3',
    'mp4' => 'm4a', 'x-m4a' => 'm4a', 'wave' => 'wav', 'x-wav' => 'wav'
  }.freeze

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

  # file: an IO with the audio; filename keeps the extension that tells the
  # provider the audio format.
  def transcribe(file:, filename:, language: 'pt', prompt: nil)
    raise Error, 'OPENROUTER_API_KEY ausente' unless self.class.available?

    file.rewind if file.respond_to?(:rewind)
    audio = Base64.strict_encode64(file.read)

    last_error = nil
    MODELS.each do |model|
      return request(model, audio, audio_format(filename), language, prompt)
    rescue KeyRejectedError
      raise
    rescue Error => e
      last_error = e
      Rails.logger.warn("[RottaTranscription] #{model} falhou: #{e.message}")
    end
    raise last_error
  end

  private

  # JSON with base64 audio is OpenRouter's primary STT format.
  def request(model, audio, format, language, prompt)
    body = { model: model, input_audio: { data: audio, format: format }, temperature: 0 }
    body[:language] = language if language.present?
    body[:prompt] = prompt if prompt.present?

    response = @http_client.post(
      ENDPOINT,
      headers: {
        'Authorization' => "Bearer #{self.class.api_key}",
        'Content-Type' => 'application/json',
        'HTTP-Referer' => ENV.fetch('FRONTEND_URL', 'https://atendimento.via-cargo.com'),
        'X-Title' => 'Chatwoot Rotta Transcription'
      },
      body: body.to_json,
      timeout: TIMEOUT
    )
    parse(response, model)
  rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, Timeout::Error, Errno::ECONNRESET => e
    raise Error, "Falha de rede no OpenRouter: #{e.class}"
  end

  def audio_format(filename)
    extension = File.extname(filename.to_s).delete('.').downcase.presence || 'webm'
    FORMAT_ALIASES.fetch(extension, extension)
  end

  def parse(response, model)
    unless response.success?
      detail = error_detail(response)
      Rails.logger.warn("[RottaTranscription] #{model} HTTP #{response.code}: #{detail}")
      # 401 is a bad key. 403 can be a per-model restriction, so the next
      # model still gets a chance.
      raise KeyRejectedError, "OpenRouter recusou a chave: #{detail}" if response.code == 401

      raise Error, "OpenRouter respondeu HTTP #{response.code}: #{detail}"
    end

    payload = response.parsed_response
    payload = JSON.parse(payload) if payload.is_a?(String)
    raise Error, 'Resposta sem texto' unless payload.is_a?(Hash)

    payload['text'].to_s.strip
  rescue JSON::ParserError
    raise Error, 'Resposta inválida do OpenRouter'
  end

  def error_detail(response)
    payload = response.parsed_response
    payload = JSON.parse(payload) if payload.is_a?(String)
    message = payload.is_a?(Hash) ? payload['error'] : payload
    message = message['message'] if message.is_a?(Hash)
    message.to_s.squish.truncate(240)
  rescue JSON::ParserError
    response.body.to_s.squish.truncate(240)
  end
end
