# Looks again at an archived client's photo once the assistant answered it (see
# Rotta::AutomaticLabels::Processor#review_archive_reply).
class Rotta::ArchiveReviewJob < ApplicationJob
  queue_as :low

  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 4

  def perform(message_id)
    message = Message.find_by(id: message_id)
    Rotta::AutomaticLabels::Processor.new(message).review_archive_reply if message
  end
end
