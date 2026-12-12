# Origin and destination of the closed clients, shown on the conversation list
# and header. Runs as soon as "Clientes Fechados" is applied; without an id,
# from config/schedule.yml, it covers the clients still missing the route.
class Rotta::ClosedRouteJob < ApplicationJob
  queue_as :default

  LABEL = 'clientes-fechados'.freeze
  PROFILE_KEY = 'rotta_move_profile'.freeze
  ROUTE_FIELDS = %w[origin destination].freeze
  ATTEMPT_TTL = 7.days.to_i

  def perform(conversation_id = nil)
    return unless defined?(ConversationAi::ProfileService)
    return pending.each { |conversation| self.class.perform_later(conversation.id) } if conversation_id.nil?

    conversation = Conversation.find_by(id: conversation_id)
    fill(conversation) if conversation&.label_list&.include?(LABEL) && route_missing?(conversation)
  end

  private

  def pending
    account = Account.find(ENV.fetch('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').to_i)
    account.conversations.tagged_with(LABEL).includes(:contact).select { |conversation| route_missing?(conversation) }
  end

  def route_missing?(conversation)
    profile = conversation.contact&.custom_attributes.to_h[PROFILE_KEY].to_h
    conversation.contact.present? && ROUTE_FIELDS.any? { |field| profile[field].blank? }
  end

  # A conversation that did not confirm the route is only read again after a
  # new message; a provider failure is retried on the next scheduled run.
  def fill(conversation)
    key = "rotta:closed_route:#{conversation.id}"
    last_message_id = conversation.messages.maximum(:id).to_s
    return if Redis::Alfred.get(key) == last_message_id

    Redis::Alfred.set(key, last_message_id, ex: ATTEMPT_TTL)
    result = ConversationAi::ProfileService.new(conversation: conversation, user: nil, route_only: true, only_missing: true).call
    Redis::Alfred.delete(key) if result[:partial]
  rescue StandardError => e
    Redis::Alfred.delete(key) if key
    Rails.logger.warn("[Rotta::ClosedRoute] conversation_id=#{conversation.id} error=#{e.class}")
  end
end
