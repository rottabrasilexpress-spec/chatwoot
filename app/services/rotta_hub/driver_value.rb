# What the driver gets is one number (28/12/2026). Typed anywhere in the chat it
# lives in the move profile and goes to the freight in the hub, where the
# service order and the costs read it; changed in the hub, it comes back here.
module RottaHub
  class DriverValue
    PROFILE = Rotta::TypedProfile::PROFILE_KEY
    FIELD = 'driver_value'.freeze
    # Somebody has just typed here: an answer of the hub about the amount before
    # does not write over it.
    JUST_TYPED = 2.minutes

    # "6 mil" would be six reais: below this it is not a driver's value.
    LOWEST = 100

    def self.amount(attributes)
      value = PaymentRules.money(attributes.to_h[PROFILE].to_h[FIELD])
      value if value.to_f >= LOWEST
    end

    # The amount changed in this save of the contact, to a valid one.
    def self.changed?(before, after)
      now = amount(after)
      now.to_f.positive? && now != amount(before)
    end

    def initialize(contact)
      @contact = contact
    end

    def push!(agent: nil, client: nil)
      value = self.class.amount(@contact.custom_attributes)
      id = freight_id
      return unless id && value.to_f.positive?

      client ||= Client.new(timeout: DocumentDesk::TIMEOUTS['save'])
      client.document({ action: 'save', freight_id: id, values: { driverCost: FreightTotal.brl(value) }, agent: agent }.compact)
    end

    # Typed here before the two were linked: the hub still has nothing.
    def missing_there?(freight)
      freight.key?('driver_cost') && !freight['driver_cost'].to_f.positive? &&
        self.class.amount(@contact.custom_attributes).to_f.positive? && freight['id'] == freight_id
    end

    # The freight the profile talks about; with two going on, nobody can tell.
    def freight_id
      active = Payments.freights(@contact).select { |freight| freight['status'] == 'active' }
      move = NewMove.current(@contact)
      return active.find { |freight| freight['id'] == move['freight_id'] }&.dig('id') if move

      active.size == 1 ? active.first['id'] : nil
    end

    # From the hub, only when the amount there is another than in the last trail.
    def follow!(freight, old_cost)
      cost = freight['driver_cost'].to_f
      return if old_cost.nil? || !cost.positive? || (cost - old_cost.to_f).abs < 0.01 || freight['id'] != freight_id

      @contact.with_lock { write!(cost) unless same?(cost) || just_typed? }
      @contact.reload
    end

    private

    def same?(cost)
      (self.class.amount(@contact.custom_attributes).to_f - cost).abs < 0.01
    end

    def just_typed?
      typed = Rotta::TypedProfile.times(@contact.custom_attributes)[FIELD]
      typed.present? && typed > JUST_TYPED.ago
    end

    # Without callbacks, as the trail itself: it does not go back to the hub.
    def write!(cost)
      typed = { PROFILE => { FIELD => FreightTotal.brl(cost) }, Rotta::TypedProfile::INPUT_KEY => [FIELD] }
      # rubocop:disable Rails/SkipsModelValidations
      @contact.update_columns(custom_attributes: Rotta::TypedProfile.merge(@contact.custom_attributes, typed))
      # rubocop:enable Rails/SkipsModelValidations
    end
  end
end
