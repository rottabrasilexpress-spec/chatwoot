# Archives a client whose route the company does not serve (see
# Rotta::AutomaticLabels::RouteDeclineArchive).
class Rotta::RouteDeclineArchiveJob < ApplicationJob
  queue_as :default

  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 4

  def perform(message_id, recheck = false) # rubocop:disable Style/OptionalBooleanParameter
    message = Message.find_by(id: message_id)
    return unless message

    result = Rotta::AutomaticLabels::RouteDeclineArchive.new(message, recheck: recheck).call
    return unless result == :continued

    self.class.set(wait: Rotta::AutomaticLabels::RouteDeclineArchive::RECHECK).perform_later(message_id, true)
  end
end
