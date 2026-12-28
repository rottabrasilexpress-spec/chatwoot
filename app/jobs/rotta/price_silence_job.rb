# Sends to the calculator a price objection the client left without an answer
# (see Rotta::AutomaticLabels::PriceSilence).
class Rotta::PriceSilenceJob < ApplicationJob
  queue_as :default

  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 4

  def perform(message_id)
    message = Message.find_by(id: message_id)
    Rotta::AutomaticLabels::PriceSilence.new(message).call if message
  end
end
