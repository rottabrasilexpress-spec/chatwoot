# Takes the driver's value typed in the chat to the freight in the hub
# (RottaHub::DriverValue). The profile is already saved: a hub out of the air is
# tried again, and a freight that no longer changes is left as it is.
class Rotta::DriverValueJob < ApplicationJob
  queue_as :default

  TRIES = 4

  def perform(contact_id, agent = nil, try = 1)
    contact = Contact.find_by(id: contact_id)
    RottaHub::DriverValue.new(contact).push!(agent: agent) if contact
  rescue RottaHub::Client::Error => e
    Rails.logger.warn("[rotta_hub] driver value contact=#{contact_id} try=#{try} #{e.message.first(120)}")
    status = e.details.to_h['http_status'].to_i
    return if try >= TRIES || (400..499).cover?(status)

    self.class.set(wait: (try * 2).minutes).perform_later(contact_id, agent, try + 1)
  end
end
