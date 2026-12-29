# Takes the quote to who came after it, once the link is made by the assistant's
# search or by the team (Rotta::LinkedQuotes::Carry).
class Rotta::LinkedCarryJob < ApplicationJob
  queue_as :default

  def perform(quoted_id, came_id, undone_link = nil)
    quoted, came = [quoted_id, came_id].map { |id| Contact.find_by(id: id) }
    return if quoted.nil? || came.nil?

    carry = Rotta::LinkedQuotes::Carry.new(quoted, came)
    undone_link ? carry.back!(undone_link) : carry.call
  end
end
