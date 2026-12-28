# Reads the payments of a closed client a moment after the last message of a
# burst: the receipt, the "segue o comprovante" and the team's answer usually
# come together. See RottaHub::PaymentWatch.
class Rotta::PaymentWatchJob < ApplicationJob
  queue_as :low

  QUIET_PERIOD = 40.seconds
  # A receipt does not wait for the rest of the conversation (Kelvin,
  # 28/12/2026): it is read at once, and the texts around it a little later.
  RECEIPT_DELAY = 2.seconds
  RUNNING_PREFIX = 'rotta:payment_watch:running:'.freeze
  RUNNING_TTL = 2.minutes.to_i
  RUNNING_RETRY = 10.seconds
  KEY_PREFIX = 'rotta:payment_watch:'.freeze
  KEY_TTL = 1.hour.to_i
  # The AI did not answer: once more, instead of waiting for the next message.
  AI_RETRY = 5.minutes
  # Switch of the automatic reading; "Conferir conversa" works by hand anyway.
  AUTOMATIC = true

  def self.schedule(message)
    return unless AUTOMATIC && (message.incoming? || message.outgoing?)
    return if message.private?
    return unless RottaHub::Client.configured? && RottaHub::PaymentReader.available?

    conversation = message.conversation
    return unless conversation&.account_id == ENV.fetch('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').to_i
    return unless RottaHub::PaymentWatch.follows?(conversation) && open_payment?(conversation.contact) && worth_reading?(message)

    Redis::Alfred.set("#{KEY_PREFIX}#{conversation.id}", message.id.to_s, ex: KEY_TTL)
    set(wait: RECEIPT_DELAY, queue: :high).perform_later(conversation.id, message.id, nil, false, true) if receipt?(message)
    set(wait: QUIET_PERIOD).perform_later(conversation.id, message.id)
  rescue StandardError => e
    Rails.logger.warn("[Rotta::PaymentWatch] schedule error=#{e.class}")
  end

  def self.open_payment?(contact)
    freight = contact && RottaHub::Payments.current_freight(contact)
    freight.present? && RottaHub::Payments.open?(freight)
  end

  def self.receipt?(message)
    message.incoming? && message.attachments.any? { |attachment| %w[image file].include?(attachment.file_type.to_s) }
  end

  # Files and voice notes may be about paying; a text only when it says so.
  def self.worth_reading?(message)
    message.attachments.any? || RottaHub::PaymentRules.talk?(message.content) || RottaHub::PaymentRules.confirmed_by_team(message.content).any?
  end

  # contact_id: a contract just signed, without a message of its own.
  # receipts: only the files, right after they arrive.
  def perform(conversation_id, message_id, contact_id = nil, retried = false, receipts = false)
    return unless AUTOMATIC

    conversation = conversation_id ? Conversation.find_by(id: conversation_id) : conversation_of(contact_id)
    return unless RottaHub::PaymentWatch.follows?(conversation)
    return if message_id && !receipts && superseded?(conversation_id, message_id)

    # Two readings at once would count and announce the same money twice.
    unless Redis::Alfred.set("#{RUNNING_PREFIX}#{conversation.id}", '1', nx: true, ex: RUNNING_TTL)
      return self.class.set(wait: RUNNING_RETRY, queue: receipts ? :high : :low).perform_later(conversation_id, message_id, contact_id, retried, receipts)
    end

    begin
      result = RottaHub::PaymentWatch.new(conversation, receipts_only: receipts).call
    ensure
      Redis::Alfred.delete("#{RUNNING_PREFIX}#{conversation.id}")
    end
    self.class.set(wait: AI_RETRY).perform_later(conversation_id, message_id, contact_id, true) if result['unread'] && !retried && !receipts
    Rails.logger.info("[Rotta::PaymentWatch] conversation_id=#{conversation.id} status=#{result['status']} marked=#{Array(result['marked']).join(',')}")
  rescue StandardError => e
    Rails.logger.warn("[Rotta::PaymentWatch] conversation_id=#{conversation_id} error=#{e.class} #{e.message.to_s.first(120)}")
  end

  private

  def superseded?(conversation_id, message_id)
    Redis::Alfred.get("#{KEY_PREFIX}#{conversation_id}") != message_id.to_s
  end

  def conversation_of(contact_id)
    contact = Contact.find_by(id: contact_id)
    contact&.conversations&.order(last_activity_at: :desc)&.limit(5)&.find { |item| RottaHub::PaymentWatch.follows?(item) }
  end
end
