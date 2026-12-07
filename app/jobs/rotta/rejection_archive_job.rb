# Archives, with a farewell, a client who refused for good (see
# Rotta::AutomaticLabels::RejectionArchive).
class Rotta::RejectionArchiveJob < ApplicationJob
  queue_as :default

  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 4

  def perform(message_id)
    message = Message.find_by(id: message_id)
    Rotta::AutomaticLabels::RejectionArchive.new(message).call if message
  end
end
