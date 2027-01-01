# Stores a contact's hub signature trail in custom_attributes['rotta_hub']
# and pushes it to every open dashboard as a contact.updated event.
#
# The write is an atomic jsonb_set on that single key under a row lock, so it
# neither races with other trail syncs nor rewrites unrelated attributes. It
# skips the model callbacks on purpose: account webhooks (n8n) never see these
# mirror updates.
module RottaHub
  class TrailStore
    KEY = 'rotta_hub'.freeze
    VERSION = 1
    UPDATED_EVENT = 'rotta_hub.updated'.freeze
    RECENT_CONTRACT_DAYS = 3
    DOC_TYPES = %w[contract service_order inventory].freeze
    DATE_FIELDS = %w[collection_date delivery_date].freeze
    FREIGHT_FIELDS = %w[id code name number status collection_date delivery_date created_at cancellation driver_cost].freeze
    DOC_FIELDS = %w[state status envelope_id sent_at deadline_at done_at can_remind signers outside].freeze

    def self.value_for(contact)
      value = contact.custom_attributes.to_h[KEY]
      value.is_a?(Hash) ? value : nil
    end

    def initialize(contact, freights:, generated_at:, notify: true)
      @contact = contact
      @freights = Array(freights).map { |freight| compact_freight(freight) }
      @generated_at = generated_at.presence || Time.current.iso8601
      @notify = notify
    end

    # Returns true when the stored trail changed.
    def save!
      heal_move
      # Most contacts are unchanged on the 10-minute sweep: skip the row lock
      # for them. The locked check below still decides for real.
      return false if same?(self.class.value_for(@contact))

      previous = nil
      changed = @contact.with_lock do
        previous = self.class.value_for(@contact)
        next false if stale?(previous) || same?(previous)

        write!
        true
      end
      return false unless changed

      @contact.reload
      lock_reopened(previous)
      follow_total(previous)
      follow_driver_cost(previous)
      cancellation = Cancellation.new(@contact, previous, @freights)
      follow_cancellation { cancellation.reactivate! }
      broadcast
      announce(previous) if @notify && previous&.dig('linked')
      follow_cancellation { cancellation.cancel! }
      close_contracts(previous)
      follow_dates(previous)
      true
    end

    # The labels never hold back the trail, which is already saved.
    def follow_cancellation
      yield
    rescue StandardError => e
      Rails.logger.error("[rotta_hub] cancellation contact=#{@contact.id} #{e.class}: #{e.message}")
    end

    # A new move deleted on the hub takes the client back to the one before.
    def heal_move
      NewMove.heal!(@contact, @freights)
    rescue StandardError => e
      Rails.logger.warn("[rotta_hub] new move heal contact=#{@contact.id} #{e.class}")
    end

    def current
      @current ||= {
        'v' => VERSION,
        'linked' => @freights.any?,
        'generated_at' => @generated_at,
        'synced_at' => Time.current.iso8601,
        'hub_url' => Client.base_url,
        'freights' => @freights
      }
    end

    private

    def compact_freight(freight)
      compact = freight.to_h.slice(*FREIGHT_FIELDS)
      # nil while the freight has no value yet.
      compact['payments'] = freight.to_h['payments'] if freight.to_h.key?('payments')
      compact['docs'] = DOC_TYPES.index_with do |type|
        doc = freight.to_h.dig('docs', type).to_h.slice(*DOC_FIELDS)
        doc['signers'] = Array(doc['signers']).map { |signer| signer.to_h.slice('role', 'status', 'signed_at', 'phone') }
        doc
      end
      fix_years(compact)
    end

    # A date typed with the old year ("05/01/2026" on a contract sent or signed
    # in December 2026) would show the parcel as a year late.
    WRONG_YEAR_AFTER = 180

    def fix_years(compact)
      signed_on = day_of(compact.dig('docs', 'contract', 'done_at')) || day_of(compact.dig('docs', 'contract', 'sent_at'))
      return compact unless signed_on

      DATE_FIELDS.each { |field| compact[field] = near(compact[field], signed_on) if compact[field] }
      return compact unless compact['payments']

      stages = Array(compact.dig('payments', 'stages')).map { |stage| stage.merge('due_date' => near(stage['due_date'], signed_on)) }
      compact.merge('payments' => compact['payments'].merge('stages' => stages))
    end

    def near(value, signed_on)
      day = day_of(value)
      return value if day.nil? || day >= signed_on - WRONG_YEAR_AFTER

      later = day.next_year
      later >= signed_on - 7 ? later.iso8601 : value
    end

    def day_of(value)
      Date.iso8601(value.to_s[/\A\d{4}-\d{2}-\d{2}/].to_s)
    rescue Date::Error
      nil
    end

    # An older hub snapshot (slow job) must not overwrite a newer one.
    def stale?(previous)
      return false if previous.blank? || previous['generated_at'].blank?

      Time.zone.parse(@generated_at) < Time.zone.parse(previous['generated_at'])
    rescue ArgumentError
      false
    end

    def same?(previous)
      previous.present? && previous['v'] == VERSION && previous['linked'] == current['linked'] &&
        previous['hub_url'] == current['hub_url'] && previous['freights'] == current['freights']
    end

    def write!
      # rubocop:disable Rails/SkipsModelValidations
      Contact.where(id: @contact.id).update_all(
        [
          "custom_attributes = jsonb_set(COALESCE(custom_attributes, '{}'::jsonb), '{#{KEY}}', ?::jsonb, true)",
          current.to_json
        ]
      )
      # rubocop:enable Rails/SkipsModelValidations
    end

    # Activity lines in the conversation plus a pop-up on every open
    # dashboard (rotta_hub.updated), from the same list of changes.
    def announce(previous)
      notes = Notes.new(@contact, previous, current)
      events = notes.create!
      return if events.blank?

      ActionCableBroadcastJob.perform_later(
        ["account_#{@contact.account_id}"],
        UPDATED_EVENT,
        {
          account_id: @contact.account_id,
          contact_id: @contact.id,
          contact_name: @contact.name,
          conversation_id: notes.conversation&.display_id,
          hub_url: current['hub_url'],
          events: events.map { |event| { text: event[:text], meta: event[:meta] } }
        }
      )
    end

    # A contract sent or signed closes the move: see RottaHub::ClosedLabel. It
    # follows the contract itself, not the notes: a client registered and sent
    # the contract in the same minutes has no earlier trail to compare with. The
    # deposit is often paid in the minutes of the signature, so the payments are
    # read a little later.
    def close_contracts(previous)
      old_freights = Array(previous&.dig('freights')).index_by { |freight| freight['id'] }
      @freights.each do |freight|
        step = contract_step(old_freights[freight['id']], freight.dig('docs', 'contract').to_h)
        next unless step

        Rotta::ContractClosedLabelJob.perform_later(@contact.id, freight['id'])
        Rotta::PaymentWatchJob.set(wait: 3.minutes).perform_later(nil, nil, @contact.id) if step == 'signed'
      end
    end

    # The total of a move changed, here or in the hub: the profile (and all that
    # reads it: contract, driver's summary, AI) gets the same amount at once.
    def follow_total(previous)
      old_freights = Array(previous&.dig('freights')).index_by { |freight| freight['id'] }
      @freights.each do |freight|
        old_total = old_freights[freight['id']]&.dig('payments', 'total').to_f
        total = freight.dig('payments', 'total').to_f
        next unless old_total.positive? && total.positive? && (old_total - total).abs >= 0.01

        FreightTotal.new(@contact, freight).follow!(old_total)
      end
    end

    # What the driver gets, changed on the hub's own screen.
    def follow_driver_cost(previous)
      old_freights = Array(previous&.dig('freights')).index_by { |freight| freight['id'] }
      @freights.each do |freight|
        value = DriverValue.new(@contact)
        next Rotta::DriverValueJob.perform_later(@contact.id) if value.missing_there?(freight)

        value.follow!(freight, old_freights[freight['id']]&.dig('driver_cost'))
      end
    end

    # Dates corrected in the hub, whatever the contract's state: between the
    # cancelled contract and the new one the freight already has the new day.
    def follow_dates(previous)
      old_freights = Array(previous&.dig('freights')).index_by { |freight| freight['id'] }
      @freights.each do |freight|
        old_dates = old_freights[freight['id']].to_h.slice(*DATE_FIELDS)
        new_dates = freight.slice(*DATE_FIELDS)
        next if old_dates.empty? || old_dates == new_dates

        Rotta::PickupFollowJob.perform_later(@contact.id, old_dates, new_dates)
      end
    end

    # 'sent' or 'signed' when the contract has just got there. A freight the chat
    # sees for the first time only counts with a contract sent these days, so a
    # first sync never closes moves of the past.
    def contract_step(old_freight, contract)
      return unless ClosedLabel::MADE_STATES.include?(contract['state'])

      step = contract['state'] == 'signed' ? 'signed' : 'sent'
      sent_on = day_of(contract['sent_at'])
      return (step if sent_on && sent_on >= RottaPickup.today - RECENT_CONTRACT_DAYS) if old_freight.nil?

      old = old_freight.dig('docs', 'contract').to_h
      return step if old['envelope_id'] != contract['envelope_id'] || ClosedLabel::MADE_STATES.exclude?(old['state'])

      step if step == 'signed' && old['state'] != 'signed'
    end

    # Only a person takes a payment off (the AI never does): from then on older
    # messages must not mark that parcel again.
    def lock_reopened(previous)
      old_freights = Array(previous&.dig('freights')).index_by { |freight| freight['id'] }
      @freights.each do |freight|
        old_stages = Array(old_freights[freight['id']]&.dig('payments', 'stages')).index_by { |stage| stage['key'] }
        reopened = Array(freight.dig('payments', 'stages')).reject { |stage| stage['paid'] || old_stages.dig(stage['key'], 'paid') != true }
        next if reopened.empty?

        Payments.new(@contact, freight['id']).update! do |entry|
          reopened.each do |stage|
            saved = (entry['stages'] ||= {})[stage['key']] ||= {}
            next if saved['lock'].present?

            saved.except!('source', 'paid_at')
            saved['lock'] = Time.current.iso8601
          end
        end
      end
    end

    def broadcast
      ActionCableBroadcastJob.perform_later(
        ["account_#{@contact.account_id}"],
        Events::Types::CONTACT_UPDATED,
        @contact.push_event_data.merge(account_id: @contact.account_id)
      )
    end
  end
end
