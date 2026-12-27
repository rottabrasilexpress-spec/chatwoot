# A person changed the total of a move, in the chat's Financeiro or in the hub.
# The value in the client's profile follows it, as typed by the team, so an
# older message of the conversation does not bring the old amount back. The
# moment is kept too: a charge sent before it no longer says the totals differ.
module RottaHub
  class FreightTotal
    PROFILE = Rotta::TypedProfile::PROFILE_KEY
    TIMES = Rotta::TypedProfile::TIMES_KEY
    FIELD = 'budget_value'.freeze

    def initialize(contact, freight)
      @contact = contact
      @freight = freight
    end

    def follow!(old_total)
      payments = Payments.new(@contact, @freight['id'])
      payments.update! { |entry| entry['total_at'] = Time.current.iso8601 }
      @contact.with_lock { write! if profile? && current? && same_deal?(old_total) }
      @contact.reload
    end

    def self.brl(value)
      whole, decimals = format('%.2f', value.to_f).split('.')
      "R$ #{whole.reverse.scan(/\d{1,3}/).join('.').reverse},#{decimals}"
    end

    private

    # What the client pays: the hub's total and the adjustments of the chat.
    def shown(total)
      stages = Payments.new(@contact, @freight['id']).entry['stages'].to_h.values
      (total.to_f + stages.sum { |stage| stage.dig('adjust', 'amount').to_f }).round(2)
    end

    def profile
      @contact.custom_attributes.to_h[PROFILE]
    end

    def profile?
      profile.is_a?(Hash) && profile.present?
    end

    # With two moves, the profile talks about the open one.
    def current?
      move = NewMove.current(@contact)
      return move['freight_id'] == @freight['id'] if move

      open = Payments.freights(@contact).select { |freight| freight['status'] == 'active' }
      open.size == 1 ? open.first['id'] == @freight['id'] : Payments.current_freight(@contact)&.dig('id') == @freight['id']
    end

    # With the contract signed, its total is the value of the client. Before
    # that, only when the profile had the amount that changed: another one is
    # about something else (a new quote, for example) and stays.
    def same_deal?(old_total)
      return true if @freight.dig('docs', 'contract', 'state') == 'signed'

      value = PaymentRules.money(profile[FIELD])
      value.nil? || [old_total, shown(old_total)].any? { |amount| (value - amount).abs < 1 }
    end

    def write!
      fields = { FIELD => self.class.brl(shown(@freight.dig('payments', 'total'))) }
      times = @contact.custom_attributes.to_h[TIMES]
      times = (times.is_a?(Hash) ? times : {}).merge(FIELD => Time.current.utc.iso8601)
      # rubocop:disable Rails/SkipsModelValidations
      Contact.where(id: @contact.id).update_all(
        [
          "custom_attributes = custom_attributes || jsonb_build_object('#{PROFILE}', ?::jsonb, '#{TIMES}', ?::jsonb)",
          profile.merge(fields).to_json, times.to_json
        ]
      )
      # rubocop:enable Rails/SkipsModelValidations
    end
  end
end
