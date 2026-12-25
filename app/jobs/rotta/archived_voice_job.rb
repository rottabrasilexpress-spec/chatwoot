# Reads an archived client's voice note (see
# Rotta::AutomaticLabels::Processor#review_archived_voice).
class Rotta::ArchivedVoiceJob < ApplicationJob
  queue_as :default

  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 4

  def perform(message_id)
    message = Message.find_by(id: message_id)
    Rotta::AutomaticLabels::Processor.new(message).review_archived_voice if message
  end
end
