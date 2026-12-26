# A person of the team wrote to a client who is waiting for one: does it settle
# the reason? See Rotta::PersonNeeded.
class Rotta::PersonAnswerJob < ApplicationJob
  queue_as :low

  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 4

  def perform(conversation_id)
    conversation = Conversation.find_by(id: conversation_id)
    Rotta::PersonNeeded.new(conversation).check if conversation
  end
end
