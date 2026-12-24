# Reads the pickup and delivery days of a closed client a moment after the last
# message of a burst: the team's proposal and the client's "pode ser" usually
# come together. See Rotta::Calendar::DateWatch.
class Rotta::DateWatchJob < ApplicationJob
  queue_as :low

  QUIET_PERIOD = 45.seconds
  AUDIO_RETRY = 2.minutes
  # The AI did not answer: twice more, instead of waiting for the next message.
  AI_RETRIES = [4.minutes, 15.minutes].freeze
  KEY_PREFIX = 'rotta:date_watch:'.freeze
  KEY_TTL = 1.hour.to_i
  AUTOMATIC = true
  # "Pode", "fechado, obrigada": short answers to a day said just before.
  SHORT_ANSWER = 90
  RECENT_MESSAGES = 8
  RECENT_WINDOW = 2.days

  def self.schedule(message)
    return unless AUTOMATIC && (message.incoming? || message.outgoing?)
    return if message.private? || !Rotta::Calendar::DateReader.available?

    conversation = message.conversation
    return unless conversation&.account_id == ENV.fetch('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').to_i
    return unless Rotta::Calendar::DateWatch.follows?(conversation) && worth_reading?(message)

    Redis::Alfred.set("#{KEY_PREFIX}#{conversation.id}", message.id.to_s, ex: KEY_TTL)
    set(wait: QUIET_PERIOD).perform_later(conversation.id, message.id)
  rescue StandardError => e
    Rails.logger.warn("[Rotta::DateWatch] schedule error=#{e.class}")
  end

  # A voice note, a text with a day in it, "foi entregue", or a short answer right
  # after one of them.
  def self.worth_reading?(message)
    return true if Rotta::Calendar::AudioText.audio?(message)

    text = message.content.to_s
    # Ready-made texts (payment board, contract notice) only repeat the dates.
    return false if message.outgoing? && Rotta::Calendar::DateWatch.ready_made?(text)
    return true if Rotta::Calendar::DateWatch.about_dates?(text, message.created_at) || Rotta::Calendar::DateWatch.goodbye?(message.conversation, text)
    return false if text.blank? || text.length > SHORT_ANSWER

    message.conversation.messages.where(private: false, message_type: %i[incoming outgoing])
           .where('messages.id < ? AND messages.created_at >= ?', message.id, RECENT_WINDOW.ago).includes(:attachments)
           .reorder(id: :desc).limit(RECENT_MESSAGES).any? do |item|
      Rotta::Calendar::DateWatch.about_dates?(Rotta::Calendar::DateWatch.text_of(item), item.created_at)
    end
  end

  def perform(conversation_id, message_id, retried = false, failures = 0)
    return unless AUTOMATIC && Redis::Alfred.get("#{KEY_PREFIX}#{conversation_id}") == message_id.to_s

    conversation = Conversation.find_by(id: conversation_id)
    return unless Rotta::Calendar::DateWatch.follows?(conversation)

    result = Rotta::Calendar::DateWatch.new(conversation).call(patient: !retried)
    self.class.set(wait: AUDIO_RETRY).perform_later(conversation_id, message_id, true) if result[:status] == 'aguarda_audio' && !retried
    Rails.logger.info("[Rotta::DateWatch] conversation_id=#{conversation.id} status=#{result[:status]} changed=#{Array(result[:changed]).join(',')}")
  rescue StandardError => e
    # The messages stay unread and go again with the next one.
    Rails.logger.warn("[Rotta::DateWatch] conversation_id=#{conversation_id} error=#{e.class} #{e.message.to_s.first(120)}")
    wait = AI_RETRIES[failures] if e.is_a?(Rotta::Calendar::DateReader::Error)
    self.class.set(wait: wait).perform_later(conversation_id, message_id, true, failures + 1) if wait
  end
end
