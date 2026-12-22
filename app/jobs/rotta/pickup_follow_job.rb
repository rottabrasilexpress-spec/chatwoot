# The hub changed the dates of a freight (RottaHub::TrailStore): the chat follows
# when it showed the same ones. Apart from the trail sync, like the labels.
class Rotta::PickupFollowJob < ApplicationJob
  queue_as :default

  retry_on StandardError, wait: 20.seconds, attempts: 3

  def perform(contact_id, old_dates, new_dates)
    contact = Contact.find_by(id: contact_id)
    RottaHub::PickupFollower.new(contact, old_dates, new_dates).follow! if contact
  end
end
