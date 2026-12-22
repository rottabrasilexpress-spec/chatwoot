# Runs when the hub reports a contract sent or signed (RottaHub::TrailStore). Apart
# from the trail sync on purpose: a label problem never holds the signature.
class Rotta::ContractClosedLabelJob < ApplicationJob
  queue_as :default

  retry_on StandardError, wait: 20.seconds, attempts: 3

  def perform(contact_id, freight_id)
    contact = Contact.find_by(id: contact_id)
    RottaHub::ClosedLabel.new(contact, freight_id).apply! if contact
  end
end
