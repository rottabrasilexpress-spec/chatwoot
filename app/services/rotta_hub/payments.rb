# The client's payments in the chat. The hub owns the parcels (value and
# paid/pending): they arrive with the signature trail. What only the chat
# knows stays in custom_attributes['rotta_payments']: how each payment was
# found, partial amounts, adjustments and the history of the timeline.
module RottaHub
  class Payments
    KEY = 'rotta_payments'.freeze
    VERSION = 1
    STAGES = PaymentRules::STAGES
    NAMES = { 'sinal' => 'Sinal', 'coleta' => 'Parcela da coleta', 'entrega' => 'Parcela da entrega' }.freeze
    LOG_LIMIT = 40
    READ_LIMIT = 30
    SAID_LIMIT = 30
    MAX_FREIGHTS = 4
    DAY_FIELDS = { 'coleta' => 'collection_date', 'entrega' => 'delivery_date' }.freeze

    attr_reader :contact, :freight_id

    def self.value_for(contact)
      value = contact.custom_attributes.to_h[KEY]
      value.is_a?(Hash) ? value : nil
    end

    def self.freights(contact)
      Array(TrailStore.value_for(contact)&.dig('freights'))
    end

    # The freight whose payments the conversation talks about: contract signed
    # and something still to receive, the active one first.
    def self.current_freight(contact)
      signed = Cancellation.live(freights(contact)).select { |freight| freight['payments'].is_a?(Hash) && freight.dig('docs', 'contract', 'state') == 'signed' }
      signed.find { |freight| open?(freight) && freight['status'] == 'active' } || signed.find { |freight| open?(freight) } || signed.first
    end

    def self.open?(freight)
      Array(freight.dig('payments', 'stages')).any? { |stage| !stage['paid'] }
    end

    # Two signed moves with something to receive: a payment could be for either.
    def self.ambiguous?(contact)
      freights(contact).count { |freight| freight.dig('docs', 'contract', 'state') == 'signed' && freight['status'] == 'active' && open?(freight) } > 1
    end

    def initialize(contact, freight_id)
      @contact = contact
      @freight_id = freight_id.to_s
    end

    def freight
      self.class.freights(@contact).find { |item| item['id'] == @freight_id }
    end

    def entry
      self.class.value_for(@contact)&.dig('freights', @freight_id).to_h
    end

    # The pickup and the delivery day, as the calendar shows them.
    def days
      @days ||= Rotta::Calendar::FreightDates.shown(@contact, freight)
    end

    # The parcels as the chat shows them, with adjustments and partial amounts.
    def stages
      Array(freight&.dig('payments', 'stages')).map { |stage| stage_view(stage) }
    end

    def summary
      list = stages
      total = list.sum { |stage| stage['due'] }.round(2)
      received = list.sum { |stage| stage['received'] }.round(2)
      {
        'total' => total, 'contract_total' => freight&.dig('payments', 'total').to_f, 'received' => received,
        'remaining' => [total - received, 0].max.round(2), 'stages' => list,
        'next' => list.find { |stage| !stage['paid'] }&.dig('key')
      }
    end

    # Yields this freight's entry for changes, under a row lock; only this key
    # of the contact is written, like the signature trail.
    def update!
      changed = @contact.with_lock do
        value = self.class.value_for(@contact)&.deep_dup || { 'v' => VERSION, 'freights' => {} }
        value['freights'] ||= {}
        item = value['freights'][@freight_id] ||= {}
        before = item.to_json
        yield item
        trim(item)
        next false if item.to_json == before

        value['freights'] = value['freights'].to_a.last(MAX_FREIGHTS).to_h if value['freights'].size > MAX_FREIGHTS
        write!(value)
        true
      end
      return false unless changed

      @contact.reload
      broadcast
      true
    end

    def self.log(item, stage:, kind:, by: nil, **extra)
      item['log'] = Array(item['log'])
      line = { 'at' => Time.current.iso8601, 'stage' => stage, 'kind' => kind, 'by' => by }.merge(extra.stringify_keys).compact
      item['log'] << line
      line
    end

    private

    def stage_view(stage)
      saved = entry.dig('stages', stage['key']).to_h
      adjustment = saved.dig('adjust', 'amount').to_f
      due = [stage['amount'].to_f + adjustment, 0].max.round(2)
      partial = saved['received'].to_f
      paid = stage['paid'] == true
      received = paid ? due : [partial, due].min.round(2)
      {
        'key' => stage['key'], 'name' => NAMES[stage['key']], 'percent' => stage['percent'], 'amount' => stage['amount'].to_f,
        'due' => due, 'received' => received, 'remaining' => [due - received, 0].max.round(2), 'paid' => paid,
        'paid_at' => paid ? saved['paid_at'] || stage['paid_at'] : nil, 'due_date' => due_date(stage),
        'adjust' => saved['adjust'], 'review' => paid ? nil : saved['review'], 'source' => paid ? saved['source'] : nil,
        'promise' => paid ? nil : saved['promise']
      }.compact
    end

    # Due on the day of the calendar. Another day chosen in the hub stays.
    def due_date(stage)
      field = DAY_FIELDS[stage['key']]
      due = stage['due_date'].to_s.first(10)
      field && due.present? && due == freight[field].to_s.first(10) ? days[field] : stage['due_date']
    end

    def trim(item)
      item['log'] = Array(item['log']).last(LOG_LIMIT) if item['log']
      item['read'] = item['read'].to_a.last(READ_LIMIT).to_h if item['read']
      item['said'] = item['said'].to_a.last(SAID_LIMIT).to_h if item['said']
    end

    def write!(value)
      # rubocop:disable Rails/SkipsModelValidations
      Contact.where(id: @contact.id).update_all(
        [
          "custom_attributes = jsonb_set(COALESCE(custom_attributes, '{}'::jsonb), '{#{KEY}}', ?::jsonb, true)",
          value.merge('v' => VERSION, 'updated_at' => Time.current.iso8601).to_json
        ]
      )
      # rubocop:enable Rails/SkipsModelValidations
    end

    def broadcast
      ActionCableBroadcastJob.perform_later(
        ["account_#{@contact.account_id}"], Events::Types::CONTACT_UPDATED,
        @contact.push_event_data.merge(account_id: @contact.account_id)
      )
    end
  end
end
