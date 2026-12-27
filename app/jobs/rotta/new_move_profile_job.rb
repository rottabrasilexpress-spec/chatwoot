# Fills the profile of a move just started with what the client already said
# about it, so the contract does not open empty.
class Rotta::NewMoveProfileJob < ApplicationJob
  queue_as :default

  def perform(conversation_id)
    return unless defined?(ConversationAi::ProfileService)

    conversation = Conversation.find_by(id: conversation_id)
    return if conversation&.contact.nil?

    ConversationAi::ProfileService.new(conversation: conversation, user: nil, with_addresses: true).call
  rescue StandardError => e
    Rails.logger.warn("[Rotta::NewMoveProfile] conversation_id=#{conversation_id} error=#{e.class}")
  end
end
