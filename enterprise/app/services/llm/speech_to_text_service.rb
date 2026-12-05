# Blob-in, text-out audio transcription shared by voice-note attachments
# (Messages::AudioTranscriptionService) and voice-call recordings
# (Voice::CallTranscriptionService).
class Llm::SpeechToTextService < Llm::LegacyBaseOpenAiService
  include Integrations::LlmInstrumentation

  # OpenAI's transcription endpoint hard limit is 25 MB *decimal* (25_000_000), not
  # binary (25.megabytes = 26_214_400) — using the binary form leaks the 25.0–26.2 MB
  # range to the API as 413s. Long audio (~70+ min Opus) keeps the source audio but
  # skips transcription.
  BYTE_LIMIT = 25_000_000

  attr_reader :blob, :account, :transcription_model, :language, :prompt

  # Transcription runs on Captain's OpenAI credentials and consumes its response credits.
  def self.available_for?(account)
    return false unless account.feature_enabled?('captain_integration')
    return false if account.audio_transcriptions.blank?

    account.usage_limits[:captain][:responses][:current_available].positive?
  end

  # On-demand transcription (an agent clicks "Transcrever áudio" or dictates a
  # reply) only needs an OpenAI key: it is a single, explicit request, so it
  # does not depend on the Captain plan flag or credit pool.
  def self.manual_available?(account = nil)
    openai_credential(account).present?
  end

  # Same order as Captain tasks: the account's own OpenAI integration first,
  # then the installation-wide key.
  def self.openai_credential(account)
    hook_key = account&.hooks&.find_by(app_id: 'openai', status: 'enabled')&.settings&.dig('api_key').presence
    return { api_key: hook_key, source: :hook } if hook_key

    system_key = InstallationConfig.find_by(name: 'CAPTAIN_OPEN_AI_API_KEY')&.value.presence
    { api_key: system_key, source: :system } if system_key
  end

  def self.too_large?(blob)
    blob.present? && blob.byte_size > BYTE_LIMIT
  end

  # rubocop:disable Lint/MissingSuper
  def initialize(blob:, account:, language: nil, prompt: nil)
    @blob = blob
    @account = account
    @language = language
    @prompt = prompt
    @transcription_model = Llm::FeatureRouter.resolve(feature: 'audio_transcription', account: account)[:model]
    build_client
  end
  # rubocop:enable Lint/MissingSuper

  def perform
    temp_file_path = fetch_audio_file
    transcribed_text = nil

    File.open(temp_file_path, 'rb') do |file|
      transcribed_text = instrument_audio_transcription(instrumentation_params(temp_file_path)) do
        # temperature: 0.0 minimises hallucinations on silence / near-silent
        # audio; non-zero values trigger spiraling repeats — well-documented
        # behaviour across OpenAI transcription models.
        parameters = {
          model: transcription_model,
          file: file,
          temperature: 0.0
        }
        parameters[:language] = language if language.present?
        parameters[:prompt] = prompt if prompt.present?

        response = @client.audio.transcribe(parameters: parameters)
        response['text']
      end
    end

    # A key from the account's own integration is billed to that key, not to
    # the Captain credit pool.
    account.increment_response_usage if transcribed_text.present? && @credential_source != :hook
    transcribed_text
  ensure
    FileUtils.rm_f(temp_file_path) if temp_file_path.present?
  end

  private

  def build_client
    credential = self.class.openai_credential(account)
    raise 'Failed to initialize OpenAI client: no OpenAI API key configured' if credential.blank?

    @credential_source = credential[:source]
    @client = OpenAI::Client.new(
      access_token: credential[:api_key],
      uri_base: credential[:source] == :hook ? 'https://api.openai.com/' : uri_base,
      log_errors: Rails.env.development?
    )
    setup_model
  end

  def fetch_audio_file
    temp_dir = Rails.root.join('tmp/uploads/audio-transcriptions')
    FileUtils.mkdir_p(temp_dir)
    temp_file_name = "#{blob.key}-#{blob.filename}"

    if blob.filename.extension_without_delimiter.blank?
      extension = extension_from_content_type(blob.content_type)
      temp_file_name = "#{temp_file_name}.#{extension}" if extension.present?
    end

    temp_file_path = File.join(temp_dir, temp_file_name)

    File.open(temp_file_path, 'wb') do |file|
      blob.open do |blob_file|
        IO.copy_stream(blob_file, file)
      end
    end

    temp_file_path
  end

  def extension_from_content_type(content_type)
    subtype = content_type.to_s.downcase.split(';').first.to_s.split('/').last.to_s
    return if subtype.blank?

    {
      'x-m4a' => 'm4a',
      'x-wav' => 'wav',
      'x-mp3' => 'mp3'
    }.fetch(subtype, subtype)
  end

  def instrumentation_params(file_path)
    {
      span_name: 'llm.messages.audio_transcription',
      model: transcription_model,
      account_id: account&.id,
      feature_name: 'audio_transcription',
      file_path: file_path
    }
  end
end
