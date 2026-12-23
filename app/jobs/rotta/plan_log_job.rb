# Writes in the calendar's record a date change that could not be written when
# the date was saved (Supabase did not answer).
class Rotta::PlanLogJob < ApplicationJob
  queue_as :low

  WAIT = 1.minute

  retry_on RottaMovePlan::Unavailable, wait: :polynomially_longer, attempts: 10

  def perform(conversation_id, entries, scanned_id)
    conversation = Conversation.find_by(id: conversation_id)
    RottaMovePlan.for(conversation).add_entries!(entries, scanned_id: scanned_id) if conversation
  end
end
