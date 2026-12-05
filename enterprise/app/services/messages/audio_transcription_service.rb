class Messages::AudioTranscriptionService
  attr_reader :attachment, :message, :account

  def initialize(attachment)
    @attachment = attachment
    @message = attachment.message
    @account = message&.account
  end

  def perform
    return { error: 'Message not found' } if message.blank?
    unless Llm::SpeechToTextService.available_for?(account)
      return transcribe_with_open_router if Rotta::OpenRouterTranscriber.available?

      return { error: 'Transcription limit exceeded' }
    end

    return { error: 'Audio too large for transcription' } if Llm::SpeechToTextService.too_large?(attachment.file&.blob)

    transcriptions = transcribe_audio
    Rails.logger.info "Audio transcription successful: #{transcriptions}"
    { success: true, transcriptions: transcriptions }
  rescue Faraday::UnauthorizedError
    Rails.logger.warn('Skipping audio transcription: OpenAI configuration is invalid or disabled (401 Unauthorized).')
    { error: 'OpenAI configuration is invalid or disabled (401)' }
  end

  private

  # Without Captain's OpenAI key, client voice notes are transcribed through
  # OpenRouter (the key the rest of the system uses), so the automatic brief,
  # "Preencher com IA" and search can read what the client said.
  def transcribe_with_open_router
    transcribed_text = attachment.meta&.[]('transcribed_text').presence
    unless transcribed_text
      raise ActiveStorage::FileNotFoundError unless attachment.file.attached?
      return { error: 'Audio too large for transcription' } if attachment.file.blob.byte_size.to_i > Rotta::OpenRouterTranscriber::BYTE_LIMIT

      transcribed_text = attachment.file.blob.open do |file|
        Rotta::OpenRouterTranscriber.new.transcribe(file: file, filename: attachment.file.filename.to_s)
      end.to_s.strip
      update_transcription(transcribed_text)
    end
    { success: true, transcriptions: transcribed_text }
  rescue Rotta::OpenRouterTranscriber::Error => e
    Rails.logger.warn("[AudioTranscription] OpenRouter falhou attachment_id=#{attachment.id}: #{e.message}")
    { error: e.message }
  end

  def transcribe_audio
    transcribed_text = attachment.meta&.[]('transcribed_text') || ''
    return transcribed_text if transcribed_text.present?

    transcribed_text = Llm::SpeechToTextService.new(blob: attachment.file.blob, account: account).perform
    update_transcription(transcribed_text)
    transcribed_text
  end

  def update_transcription(transcribed_text)
    return if transcribed_text.blank?

    attachment.update!(meta: (attachment.meta || {}).merge('transcribed_text' => transcribed_text))
    message.reload.send_update_event

    return unless ChatwootApp.advanced_search_allowed?

    message.reindex
  end
end
