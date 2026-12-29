# Calls who goes on with the move, if that person did not write first.
class Rotta::LinkedCallJob < ApplicationJob
  queue_as :default

  def perform(conversation_id, other_id)
    conversation = Conversation.find_by(id: conversation_id)
    other = conversation && conversation.account.contacts.find_by(id: other_id)
    return unless other

    later = Rotta::LinkedQuotes::Handoff.new(conversation).call_other(other)
    self.class.set(wait_until: later).perform_later(conversation_id, other_id) if later
  end
end
