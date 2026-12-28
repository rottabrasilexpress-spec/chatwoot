# Starts the "Fazer contrato" check in the background:
# - when the client sends a document (PDF or picture) in a conversation that is
#   in a quote stage or in Clientes Fechados;
# - when any new message arrives in a conversation that already has a check,
#   so the stored check keeps up with the chat.
# Only the last message of a burst runs, QUIET_PERIOD after it.
class Rotta::ContractPrecheckJob < ApplicationJob
  queue_as :low

  QUIET_PERIOD = 45.seconds
  # A document is the moment somebody is about to make the contract.
  DOCUMENT_QUIET_PERIOD = 10.seconds
  PENDING_PREFIX = 'rotta:contract_precheck:pending:'.freeze

  def self.schedule(message)
    return if message.private? || !(message.incoming? || message.outgoing?)

    conversation = message.conversation
    return unless conversation && conversation.account_id == Rotta::AutoProfileJob.account_id
    return if conversation.rotta_archived?
    return unless trigger?(conversation, message)

    Redis::Alfred.set("#{PENDING_PREFIX}#{conversation.id}", message.id.to_s, ex: 1.hour.to_i)
    set(wait: document?(message) ? DOCUMENT_QUIET_PERIOD : QUIET_PERIOD).perform_later(conversation.id, message.id)
  rescue StandardError => e
    Rails.logger.warn("[Rotta::ContractPrecheck] schedule error=#{e.class}")
  end

  def self.trigger?(conversation, message)
    return true if RottaHub::ContractPrecheck.read(conversation)
    return false unless message.incoming? && document?(message)

    labels = conversation.label_list.map { |label| Rotta::AutoProfileJob.canonical(label) }
    labels.intersect?(RottaHub::ClientPaper::LABELS)
  end

  # WhatsApp media arrives as "[image]" / "[document]" first; the file is
  # attached a few seconds later by RottaUazapiMessageMediaSyncJob.
  MEDIA_PLACEHOLDER = /\A\[(?:image|document|arquivo)(?:message)?\]\z/i

  def self.document?(message)
    return true if message.attachments.any? { |attachment| %w[image file].include?(attachment.file_type.to_s) }

    message.content.to_s.strip.match?(MEDIA_PLACEHOLDER)
  end

  def perform(conversation_id, message_id)
    key = "#{PENDING_PREFIX}#{conversation_id}"
    return unless Redis::Alfred.get(key) == message_id.to_s

    Redis::Alfred.delete(key)
    conversation = Conversation.find_by(id: conversation_id)
    return if conversation.nil? || conversation.contact.nil? || conversation.rotta_archived?
    return if RottaHub::ContractPrecheck.ready(conversation)

    started = Time.current
    RottaHub::ContractPrecheck.new(conversation).call
    Rails.logger.info("[Rotta::ContractPrecheck] conversation_id=#{conversation.id} seconds=#{(Time.current - started).round}")
  end
end
