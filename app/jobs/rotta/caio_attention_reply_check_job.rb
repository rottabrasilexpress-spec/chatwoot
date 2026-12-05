# Calls Caio when a client's question after the quote stayed unanswered.
class Rotta::CaioAttentionReplyCheckJob < ApplicationJob
  queue_as :low

  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 4

  def perform(message_id)
    message = Message.find_by(id: message_id)
    Rotta::AutomaticLabels::Processor.new(message).check_unanswered if message
  end
end
