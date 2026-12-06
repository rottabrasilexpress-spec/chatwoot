# Judges a client audio for Caio Atenção by the assistant's answer to it.
class Rotta::CaioAudioReviewJob < ApplicationJob
  queue_as :low

  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 4

  def perform(message_id)
    message = Message.find_by(id: message_id)
    Rotta::AutomaticLabels::Processor.new(message).review_audio if message
  end
end
