# The contract and the move profile say the same (28/12/2026): the value and the
# services changed while making the contract go to the profile, as typed by the
# team. Before this the next contract brought back what had been taken out.
module RottaHub
  class ProfileKeeper
    PROFILE = Rotta::TypedProfile::PROFILE_KEY
    COUNTS = { 'helpersOrigin' => 'helpers_origin', 'helpersDestination' => 'helpers_destination' }.freeze
    LISTS = { 'disassemblyItems' => 'disassembly_items', 'assemblyItems' => 'assembly_items' }.freeze
    NOT_NEEDED = 'Não precisa'.freeze

    def initialize(contact, freight_id)
      @contact = contact
      @freight_id = freight_id
    end

    def keep!(values)
      return unless profile_freight?

      @contact.with_lock do
        profile = @contact.custom_attributes.to_h[PROFILE].to_h
        news = self.class.news(profile, values.to_h)
        next if news.empty?

        typed = { PROFILE => news, Rotta::TypedProfile::INPUT_KEY => news.keys }
        @contact.update!(custom_attributes: Rotta::TypedProfile.merge(@contact.custom_attributes, typed))
      end
    end

    # Only what is really different: the same list written in another way stays
    # as it was, and is not marked as typed.
    def self.news(profile, values)
      found = {}
      COUNTS.each { |from, field| found[field] = values[from].to_i if values.key?(from) && values[from].to_i != profile[field].to_i }
      LISTS.each do |from, field|
        next if !values.key?(from) || plain(values[from]) == plain(profile[field])

        found[field] = plain(values[from]).empty? ? NOT_NEEDED : values[from].to_s.strip
      end
      value = PaymentRules.money(values['freightValue'])
      found['budget_value'] = values['freightValue'].to_s.strip if value&.positive? && value != PaymentRules.money(profile['budget_value'])
      driver = PaymentRules.money(values['driverCost'])
      found['driver_value'] = values['driverCost'].to_s.strip if driver&.positive? && driver != PaymentRules.money(profile['driver_value'])
      found
    end

    # "Não precisa" and an empty list are the same answer.
    def self.plain(list)
      text = list.to_s.downcase.gsub(/[^[:alnum:]]+/, ' ').strip
      text.match?(/\An(?:ã|a)o(?: precisa)?(?: |\z)/) ? '' : text
    end

    private

    # With two moves going on, the profile talks about the open one.
    def profile_freight?
      move = NewMove.current(@contact)
      return move['freight_id'] == @freight_id if move

      Payments.freights(@contact).none? { |freight| freight['status'] == 'active' && freight['id'] != @freight_id }
    end
  end
end
