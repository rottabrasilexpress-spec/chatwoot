# Reads a closed client's voice note for Caio Atenção (see
# Rotta::AutomaticLabels::Processor#review_closed_voice).
class Rotta::ClosedVoiceReviewJob < ApplicationJob
  queue_as :low

  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 4

  def perform(message_id)
    message = Message.find_by(id: message_id)
    Rotta::AutomaticLabels::Processor.new(message).review_closed_voice if message
  end
end
