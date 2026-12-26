# Tells Caio on WhatsApp that this client wants to close.
class Rotta::ClosingNoticeJob < ApplicationJob
  queue_as :low

  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 4

  def perform(message_id, category)
    message = Message.find_by(id: message_id)
    Rotta::AutomaticLabels::ClosingNotice.new(message, category).call if message
  end
end
