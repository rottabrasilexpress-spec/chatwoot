# A client whose reason was already settled wrote again: is it something new that
# nobody answered? See Rotta::PersonNeeded#came_back!.
class Rotta::PersonReturnJob < ApplicationJob
  queue_as :low

  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 4

  def perform(conversation_id, message_id, reason = nil)
    conversation = Conversation.find_by(id: conversation_id)
    Rotta::PersonNeeded.new(conversation).came_back!(message_id, reason) if conversation
  end
end
