# The client sent a file: is it his document? If so, the contract is prepared
# right away (RottaHub::ClientPaper), with the assistant on or off.
class Rotta::ClientPaperJob < ApplicationJob
  queue_as :default

  QUEUED_PREFIX = 'rotta:client_paper:queued:'.freeze

  def self.schedule(message)
    return if message.private? || !message.incoming? || message.attachments.none?
    return unless RottaHub::Client.configured? && RottaHub::PaperReader.available?
    return unless RottaHub::ClientPaper.follows?(message.conversation)
    return unless Redis::Alfred.set("#{QUEUED_PREFIX}#{message.id}", 1, nx: true, ex: 1.day.to_i)

    perform_later(message.id)
  rescue StandardError => e
    Rails.logger.warn("[Rotta::ClientPaper] schedule error=#{e.class}")
  end

  def perform(message_id)
    message = Message.find_by(id: message_id)
    return unless message && RottaHub::ClientPaper.follows?(message.conversation)

    found = RottaHub::ClientPaper.new(message.conversation).arrived!(message)
    Rails.logger.info("[Rotta::ClientPaper] conversation_id=#{message.conversation_id} kind=#{found ? found['kind'] : '-'}")
  rescue StandardError => e
    Rails.logger.warn("[Rotta::ClientPaper] message_id=#{message_id} error=#{e.class} #{e.message.to_s.first(120)}")
  end
end
