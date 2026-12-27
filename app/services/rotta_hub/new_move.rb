# The same client moving again. The hub gets another freight of the same person
# (hub-completo: api/integrations/chatwoot/_lib/freight-moves.ts); what the chat
# keeps one of per client starts over: the move profile now and the calendar
# when the new contract brings its dates. A copy of what was there stays in
# custom_attributes['rotta_moves']['past'], and "Desfazer" puts it back.
#
# The conversation is the same one, so everything that reads it for the profile
# begins at 'since': without that the old addresses and items would come back.
module RottaHub
  class NewMove
    KEY = 'rotta_moves'.freeze
    PROFILE_KEY = Rotta::TypedProfile::PROFILE_KEY
    TYPED_KEY = Rotta::TypedProfile::TIMES_KEY
    # What belongs to one move and is kept on the client: a copy goes to 'past'.
    SAVED = { 'profile' => PROFILE_KEY, 'typed' => TYPED_KEY, 'photos' => AssemblyPhotoLinker::KEY }.freeze
    PAST_LIMIT = 5
    LOCK_SECONDS = 150
    # The trail may still be on its way right after a move begins.
    SETTLING = 10.minutes
    # A pause this long after the previous move is where the new talk begins.
    QUIET = 5.days
    ZONE = RottaPickup::TIME_ZONE

    class << self
      def value_for(contact)
        value = contact&.custom_attributes.to_h[KEY]
        value.is_a?(Hash) ? value : {}
      end

      # The move in progress, nil for a client who never started another one.
      def current(contact)
        value_for(contact)['current'].presence
      end

      def since(contact)
        at = current(contact)&.dig('since')
        at && Time.zone.parse(at)
      rescue ArgumentError
        nil
      end

      # The conversation's messages that belong to the move in progress.
      def scope(messages, contact)
        from = since(contact)
        from ? messages.where('messages.created_at >= ?', from) : messages
      end

      # Until the new contract is made, the calendar is about the move before.
      def waiting?(contact)
        move = current(contact)
        move.present? && move['calendar'].nil?
      end

      # The dates of the calendar, unless they are the previous move's.
      def pickup(conversation)
        conversation&.rotta_pickup unless waiting?(conversation&.contact)
      end

      # The profile of one freight: the previous ones have theirs in 'past'.
      def profile_for(contact, freight_id)
        move = current(contact)
        old = value_for(contact)['past'].to_a.reverse.find { |item| item['freight_id'] == freight_id } if move && move['freight_id'] != freight_id
        value = old ? old['profile'] : contact&.custom_attributes.to_h[PROFILE_KEY]
        value.is_a?(Hash) ? value : {}
      end

      # The profile of the move that is on the calendar.
      def calendar_profile(contact)
        profile_for(contact, waiting?(contact) ? current(contact)['previous_freight_id'] : current(contact)&.dig('freight_id'))
      end

      # The new freight was deleted on the hub, or the answer of "Desfazer" got
      # lost: the client goes back to the move before. `freights`: the hub's.
      def heal!(contact, freights)
        return if freights.blank? || !waiting?(contact)

        move = current(contact)
        return if freights.any? { |item| item['id'] == move['freight_id'] } || Time.zone.parse(move['at']) > SETTLING.ago

        restore!(contact, move['freight_id'])
      end

      def restore!(contact, freight_id)
        write(contact) do |value, attributes|
          index = value['past'].rindex { |item| item['next'] == freight_id }
          next unless index

          value['undone'] = { 'freight_id' => freight_id, 'at' => Time.current.iso8601, 'profile' => attributes[PROFILE_KEY] }
          old = value['past'].delete_at(index)
          value['current'] = old['before']
          SAVED.each { |name, key| old[name] ? attributes[key] = old[name] : attributes.delete(key) }
        end
      end

      # The freight "Fazer contrato" is about when nobody chose one.
      def waiting_freight_id(contact)
        id = current(contact)&.dig('freight_id')
        freight = Payments.freights(contact).find { |item| item['id'] == id }
        id if freight && [nil, 'missing'].include?(freight.dig('docs', 'contract', 'state'))
      end
    end

    def initialize(contact, conversation:, user:, client: nil)
      @contact = contact
      @conversation = conversation
      @user = user
      @client = client
    end

    # What the pop-up says before anybody clicks.
    def info(freight)
      money = Payments.new(@contact, freight['id']).summary if freight['payments']
      delivery = day(shown_dates(freight)['delivery_date'])
      {
        freight_id: freight['id'], number: freight['number'] || 1, can_undo: undoable?(freight), since: suggested_since(freight).iso8601,
        remaining: money && money['remaining'].positive? ? money['remaining'] : nil,
        delivery_on: delivery && delivery >= RottaPickup.today ? delivery.iso8601 : nil
      }
    end

    # Returns the new freight's id and whether it began now: a second agent gets
    # the one already open.
    def start!(freight, since:, new_id:)
      from = start_day(since)
      alone do
        id = ask('new_move', freight_id: freight['id'], new_id: new_id)['freight_id']
        [id, reset!(freight, id, from)]
      end
    end

    def undo!(freight)
      raise DocumentDesk::Error, 'Este transporte não pode mais ser desfeito.' unless undoable?(freight)

      alone do
        begin
          ask('undo_move', freight_id: freight['id'])
        rescue Client::Error => e
          # Already gone from the hub: only the chat's side is missing.
          raise unless e.details['http_status'] == 404
        end
        self.class.restore!(@contact, freight['id'])
      end
    end

    def clear!(freight, types:, accept_signed:)
      alone { ask('clear', freight_id: freight['id'], types: types, accept_signed: accept_signed) }
    end

    def note(text)
      return if @conversation.nil? || @conversation.rotta_archived?

      @conversation.messages.create!(account_id: @conversation.account_id, inbox_id: @conversation.inbox_id, message_type: :activity,
                                     content: "Hub Rotta · #{text}")
    rescue ActiveRecord::ActiveRecordError => e
      Rails.logger.warn("[rotta_hub] new move note: #{e.message}")
    end

    # The new contract brought its dates: the helpers already hired, the proofs
    # of delivery and the log of the previous move leave the calendar's record.
    def self.calendar_moved!(conversation)
      contact = conversation.contact
      plan = RottaMovePlan.for(conversation)
      old = { 'helpers' => plan.helpers, 'watch' => plan.watch.slice('done', 'proof'), 'date_log' => plan.date_log }
      last_id = conversation.messages.maximum(:id)
      plan.change! { { helpers: {}, date_log: [], watch: { 'scanned_id' => last_id } } }
      write(contact) do |value|
        value['current']['calendar'] = Time.current.iso8601 if value['current']
        value['past'].last['plan'] = old if value['past'].present?
      end
    rescue RottaMovePlan::Unavailable => e
      Rails.logger.warn("[rotta_hub] calendar of the new move conversation=#{conversation.display_id} #{e.message}")
    end

    # Changes this key, and the profile with it, under a row lock.
    def self.write(contact)
      contact.with_lock do
        attributes = contact.custom_attributes.to_h.deep_dup
        value = attributes[KEY].is_a?(Hash) ? attributes[KEY] : {}
        value['past'] = Array(value['past'])
        yield value, attributes
        value['past'] = value['past'].last(PAST_LIMIT)
        contact.update!(custom_attributes: attributes.merge(KEY => value))
      end
    end

    private

    # One change at a time for each client, whoever clicked.
    def alone
      key = "rotta_hub:new_move:#{@contact.id}"
      unless Redis::Alfred.set(key, '1', nx: true, ex: LOCK_SECONDS)
        raise DocumentDesk::Error, 'Outra pessoa está mexendo nos transportes deste cliente. Espere um instante e tente de novo.'
      end

      begin
        yield
      ensure
        Redis::Alfred.delete(key)
      end
    end

    # The check runs with the client locked: a repeated request must not keep a
    # copy of the profile that is already empty.
    def reset!(freight, new_id, from)
      pickup = @conversation && (@conversation.rotta_pickup || RottaPickup.from_name(@conversation))
      dates = pickup && %w[starts_on ends_on delivery_on].index_with { |field| pickup.public_send(field)&.iso8601 }
      began = false
      self.class.write(@contact) do |value, attributes|
        if value['current']&.dig('freight_id') == new_id
          value['current']['since'] = from.iso8601
          next
        end

        began = true
        value['past'] << { 'freight_id' => freight['id'], 'next' => new_id, 'at' => Time.current.iso8601, 'before' => value['current'], 'pickup' => dates }
                         .merge(SAVED.transform_values { |key| attributes[key] }).compact
        value['current'] = { 'freight_id' => new_id, 'previous_freight_id' => freight['id'], 'at' => Time.current.iso8601, 'by' => @user&.name,
                             'since' => from.iso8601 }.compact
        SAVED.each_value { |key| attributes.delete(key) }
        attributes[PROFILE_KEY] = {}
      end
      began
    end

    # Only the move in progress, before any document or payment.
    def undoable?(freight)
      move = self.class.current(@contact)
      return false unless move && move['freight_id'] == freight['id'] && move['calendar'].nil?

      freight['docs'].to_h.values.all? { |doc| [nil, 'missing'].include?(doc['state']) } &&
        Array(freight.dig('payments', 'stages')).none? { |stage| stage['paid'] }
    end

    def shown_dates(freight)
      Rotta::Calendar::FreightDates.shown(@contact, freight)
    end

    # The first message after the last long pause since the previous move; the
    # person confirms it in the pop-up.
    def suggested_since(freight)
      done = [day(shown_dates(freight)['delivery_date']), day(freight.dig('docs', 'contract', 'done_at'))].compact.select { |date| date <= RottaPickup.today }.max
      return RottaPickup.today if done.nil? || @conversation.nil?

      times = @conversation.messages.where(private: false, message_type: %i[incoming outgoing])
                           .where('messages.created_at >= ?', done.in_time_zone(ZONE)).reorder(:created_at, :id).pluck(:created_at)
      after = times.each_cons(2).select { |before, later| later - before >= QUIET }.last&.last
      (after || times.first || Time.current).in_time_zone(ZONE).to_date
    end

    def start_day(value)
      date = RottaPickup.parse_date(value)
      raise DocumentDesk::Error, 'Escolha desde que dia a conversa fala do novo transporte.' if date.nil? || date > RottaPickup.today

      date.in_time_zone(ZONE)
    end

    def day(value)
      Date.iso8601(value.to_s[/\A\d{4}-\d{2}-\d{2}/].to_s)
    rescue Date::Error
      nil
    end

    def ask(action, **body)
      (@client || Client.new(timeout: 60)).document(body.merge(action: action, agent: @user&.name))
    end
  end
end
