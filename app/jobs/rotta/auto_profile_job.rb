# "Preencher com IA" on its own. Once the AI sent the pre-quote (or the
# conversation is in a quote stage or in Clientes Fechados), every new message
# reads the move profile again after QUIET_PERIOD without messages, so origin,
# destination, date, value and item list always follow the latest the chat says.
class Rotta::AutoProfileJob < ApplicationJob
  queue_as :low

  QUIET_PERIOD = 3.minutes
  KEY_PREFIX = 'rotta:auto_profile:'.freeze
  KEY_TTL = 1.hour.to_i
  ACTIVE_LABELS = (Rotta::AutomaticLabels::Processor::BUDGET_STAGES + %w[clientes-fechados]).freeze

  def self.schedule(message)
    return unless defined?(ConversationAi::ProfileService)
    return unless message.incoming? || message.outgoing?
    return if message.private?

    conversation = message.conversation
    return unless conversation && conversation.account_id == account_id
    return if conversation.rotta_archived?
    return unless active?(conversation, message)

    Redis::Alfred.set("#{KEY_PREFIX}#{conversation.id}", message.id.to_s, ex: KEY_TTL)
    set(wait: QUIET_PERIOD).perform_later(conversation.id, message.id)
  rescue StandardError => e
    Rails.logger.warn("[Rotta::AutoProfile] schedule error=#{e.class}")
  end

  def self.active?(conversation, message)
    labels = conversation.label_list.map { |label| canonical(label) }
    return true if labels.intersect?(ACTIVE_LABELS)

    message.outgoing? && Rotta::AutomaticLabels::PreBudgetDetector.match?(message.content)
  end

  def self.canonical(value)
    I18n.transliterate(value.to_s).downcase.gsub(/[^a-z0-9]+/, '-').gsub(/^-|-$/, '').sub(/\A\d+-/, '')
  end

  def self.account_id
    ENV.fetch('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').to_i
  end

  # Only the last message of a burst runs: a newer one rescheduled the read.
  def perform(conversation_id, message_id)
    key = "#{KEY_PREFIX}#{conversation_id}"
    return unless Redis::Alfred.get(key) == message_id.to_s

    Redis::Alfred.delete(key)
    conversation = Conversation.find_by(id: conversation_id)
    return if conversation.nil? || conversation.contact.nil? || conversation.rotta_archived?

    result = ConversationAi::ProfileService.new(conversation: conversation, user: nil).call
    Rails.logger.info("[Rotta::AutoProfile] conversation_id=#{conversation.id} changed=#{Array(result[:changed_fields]).join(',')}")
  rescue StandardError => e
    Rails.logger.warn("[Rotta::AutoProfile] conversation_id=#{conversation_id} error=#{e.class}")
  end
end
