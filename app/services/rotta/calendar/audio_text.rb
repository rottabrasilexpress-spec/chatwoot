# What was said in a voice note, transcribed once and kept with the file. Only
# the calendar uses it: the conversation shows the audio exactly as before.
class Rotta::Calendar::AudioText
  KEY = 'rotta_transcript'.freeze
  # Before its file arrives, a voice note is only this text.
  PLACEHOLDER = /\A\s*(?:\[(?:audio|áudio|ptt|voice)(?:message)?\]|📁\s*audiomessage)\s*\z/i
  # Voice notes transcribed at the same time.
  TOGETHER = 4

  class << self
    def audio?(message)
      files_of(message).any? || message.content.to_s.match?(PLACEHOLDER)
    end

    def of(message)
      files_of(message).filter_map { |file| known(file).presence }.join(' ').strip
    end

    # Nobody listened to it yet, or its file is still on the way.
    def pending?(message)
      files = files_of(message)
      files.any? ? files.any? { |file| known(file).nil? } : message.content.to_s.match?(PLACEHOLDER)
    end

    def listen(messages)
      files = messages.flat_map { |message| files_of(message) }.select { |file| known(file).nil? && file.file.attached? }
      files.each_slice(TOGETHER) do |slice|
        # The database is only used here, never inside the threads.
        texts = slice.map { |file| file.file.blob }.map { |blob| Thread.new { transcribe(blob) } }.map(&:value)
        slice.zip(texts).each { |file, text| keep(file, text) if text }
      end
    end

    private

    def files_of(message)
      message.attachments.select { |file| file.file_type.to_s == 'audio' }
    end

    # '' is an audio without speech: listened to, nothing said.
    def known(file)
      meta = file.meta.to_h
      meta['transcribed_text'].presence || meta[KEY]
    end

    # No callbacks: nothing changes on the screen of the conversation.
    def keep(file, text)
      file.update_columns(meta: file.meta.to_h.merge(KEY => text)) # rubocop:disable Rails/SkipsModelValidations
    end

    # nil when it could not be done now: the next reading tries again.
    def transcribe(blob)
      return if blob.byte_size.to_i > Rotta::OpenRouterTranscriber::BYTE_LIMIT

      blob.open { |audio| Rotta::OpenRouterTranscriber.new.transcribe(file: audio, filename: filename(blob)) }.to_s.squish
    rescue StandardError => e
      Rails.logger.warn("[Rotta::Calendar] audio not transcribed blob=#{blob.id} error=#{e.class}")
      nil
    end

    # WhatsApp voice notes may come without the extension that tells the format.
    def filename(blob)
      name = blob.filename.to_s
      return name if blob.filename.extension_without_delimiter.present?

      "#{name}.#{blob.content_type.to_s.downcase.split(';').first.to_s.split('/').last.presence || 'ogg'}"
    end
  end
end
