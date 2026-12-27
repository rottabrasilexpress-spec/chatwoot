# Making the contract closes the move (rule of 22/12/2026): "Clientes
# Fechados" goes on the client's conversation with the pickup date, and every
# other label comes off, except Caio Atenção, which only a person removes.
#
# It happens when an agent opens the contract in the chat ("Fazer contrato")
# and when the hub reports the contract sent or signed, whoever sent it. It
# runs once per contract, so a label an agent takes off afterwards stays off.
module RottaHub
  class ClosedLabel
    CLOSED = RottaPickup::CLOSED_LABEL
    FINISHED = RottaPickup::FINISHED_LABEL
    AUTOMATION_KEY = 'contract_closed'.freeze
    UPDATED_EVENT = 'rotta_hub.labels_updated'.freeze
    KEPT = %w[caio-atencao].freeze
    MADE_STATES = %w[sending sent viewed partial signed].freeze
    MISSING_DATE = 'sem_data'.freeze
    CHAT_DAY = %r{\A(?:dia\s+)?(\d{1,2})[/.-](\d{1,2})(?:[/.-](\d{4}|\d{2}))?\z}i

    # What changed on the conversation: { added:, removed:, kept: }.
    attr_reader :changes

    # The agent opened the contract from the chat. The hub has no dates yet:
    # the pickup already scheduled counts, then an exact day of the profile.
    # Without one the label waits for the contract to be sent, with its date.
    def self.for_draft(conversation, key:, freight_id: nil)
      profile = conversation.contact.custom_attributes.to_h['rotta_move_profile'].to_h
      new(conversation.contact, nil, conversation: conversation, draft: { key: key, freight_id: freight_id, day: exact_day(profile['move_date']) })
    end

    # "09/01" or "dia 09/01/2027"; a month, a range or "a combinar" is no day.
    def self.exact_day(text, today = RottaPickup.today)
      day, month, year = text.to_s.squish.match(CHAT_DAY)&.captures
      return unless day

      years = year ? [year.size == 2 ? 2000 + year.to_i : year.to_i] : [today.year, today.year + 1]
      years.filter_map { |value| Date.new(value, month.to_i, day.to_i) if Date.valid_date?(value, month.to_i, day.to_i) }
           .find { |date| date >= today }
    end

    def initialize(contact, freight_id, conversation: nil, draft: nil)
      @contact = contact
      @account = contact.account
      @conversation = conversation
      @draft = draft
      @changes = { added: [], removed: [], kept: [] }
      @freight = Array(TrailStore.value_for(contact)&.dig('freights')).find { |freight| freight['id'] == freight_id } unless draft
    end

    # Returns the outcome: 'applied', the reason nothing changed, or nil when
    # there is nothing to do.
    def apply!
      return unless @draft || MADE_STATES.include?(contract['state'])
      return if Cancellation.canceled?(@freight)

      conversation = target_conversation
      return if conversation.nil? || handled?

      pickup = nil
      outcome = conversation.with_lock do
        reason = 'ja_finalizado' if finished_move?(conversation)
        pickup = save_pickup(conversation) unless reason
        reason ||= MISSING_DATE if pickup.nil? && conversation.label_list.exclude?(CLOSED)
        change_labels(conversation) unless reason
        reason ||= 'ja_fechado' if @changes.values_at(:added, :removed).all?(&:empty?)
        record(conversation, reason)
        reason || 'applied'
      end

      NewMove.calendar_moved!(conversation) if pickup && new_move? && NewMove.current(@contact)['calendar'].nil?
      pickup&.broadcast_schedule_change
      announce(conversation) if outcome == 'applied' && !@draft
      warn_missing_date(conversation) if outcome == MISSING_DATE && !@draft
      outcome
    end

    private

    def contract
      @freight.to_h.dig('docs', 'contract').to_h
    end

    def event_key
      return "contract_draft:#{@draft[:key]}:closed_label" if @draft

      "contract:#{contract['envelope_id'].presence || @freight['id']}:closed_label"
    end

    def logs
      RottaAutomaticLabelLog.where(account: @account, automation_key: AUTOMATION_KEY)
    end

    # A contract sent without a pickup date is tried again when it is signed.
    def handled?
      logs.where(event_key: event_key).where("COALESCE(metadata->>'reason', '') <> ?", MISSING_DATE).exists?
    end

    # The conversation already closed, then the WhatsApp one in use; an
    # archived one only when the client has no other. Never an e-mail.
    def target_conversation
      return @conversation if @conversation

      list = conversations.to_a
      list.find { |item| item.label_list.include?(CLOSED) } || list.find { |item| !item.rotta_archived? } || list.first
    end

    def conversations
      @contact.conversations.joins(:inbox).where.not(inboxes: { channel_type: 'Channel::Email' })
              .order(last_activity_at: :desc).limit(Notes::RECENT_CONVERSATIONS)
    end

    # A contract reported after the move was concluded must not bring it back.
    def finished_move?(conversation)
      conversation.label_list.include?(FINISHED) && (move_day.nil? || move_day < RottaPickup.today)
    end

    def move_day
      @draft ? @draft[:day] : RottaPickup.parse_date(@freight['collection_date'])
    end

    # Dates an agent already set for this move win over the contract. The ones
    # left from an earlier move, or guessed by this rule when the contract was
    # opened, do not.
    def save_pickup(conversation)
      current = conversation.rotta_pickup || RottaPickup.from_name(conversation)
      moving = new_move? && NewMove.waiting?(@contact)
      if current && !moving && (current.ends_on || current.starts_on) >= RottaPickup.today && !guessed?(conversation, current)
        return current if current.persisted?

        return RottaPickup.save_for!(conversation, starts_on: current.starts_on.iso8601, ends_on: current.ends_on&.iso8601,
                                               origin: { source: 'contract' })
      end
      return unless move_day

      delivery_on = RottaPickup.parse_date(@freight['delivery_date']) if @freight
      delivery_on = nil if delivery_on && delivery_on < move_day
      @guessed_day = move_day.iso8601 if @draft
      RottaPickup.save_for!(conversation, starts_on: move_day.iso8601, ends_on: nil, delivery_on: delivery_on&.iso8601,
                                         origin: { source: 'contract' })
    end

    # The contract being made is the client's new move, not the one before.
    def new_move?
      move = NewMove.current(@contact)
      move.present? && (@draft ? @draft[:freight_id].to_s : @freight['id']) == move['freight_id']
    end

    def guessed?(conversation, pickup)
      return false if @draft || move_day.nil? || pickup.ends_on || pickup.delivery_on

      logs.where(conversation: conversation).order(:id).last&.metadata.to_h['guessed_day'] == pickup.starts_on.iso8601
    end

    def change_labels(conversation)
      before = conversation.label_list.to_a
      kept = before.select { |label| KEPT.include?(Rotta::AutoProfileJob.canonical(label)) }
      @changes = { added: [CLOSED] - before, removed: before - kept - [CLOSED], kept: kept }
      return if @changes.values_at(:added, :removed).all?(&:empty?)

      conversation.rotta_pickup_confirmed = true
      conversation.update_labels(kept | [CLOSED])
    ensure
      conversation.rotta_pickup_confirmed = false
    end

    def record(conversation, reason)
      log = RottaAutomaticLabelLog.find_or_initialize_by(account: @account, event_key: event_key)
      log.update!(
        conversation: conversation, automation_key: AUTOMATION_KEY, status: reason ? 'skipped' : 'applied',
        metadata: { 'freight_id' => @freight.to_h['id'], 'reason' => reason, 'guessed_day' => @guessed_day,
                    'removed' => @changes[:removed].presence, 'labels' => conversation.label_list.to_a }.compact
      )
    end

    # Pop-up on every open dashboard: who sent the contract from the hub is
    # not known here. The agent who opened it in the chat gets the answer of
    # the request instead.
    def announce(conversation)
      ActionCableBroadcastJob.perform_later(
        ["account_#{@account.id}"], UPDATED_EVENT,
        { account_id: @account.id, contact_id: @contact.id, conversation_id: conversation.display_id,
          contact_name: self.class.plain_name(@contact), reason: contract['state'] == 'signed' ? 'signed' : 'sent' }.merge(@changes)
      )
    end

    # The contact's name carries the pickup date ("Maria 23/12/2026").
    def self.plain_name(contact)
      contact.name.to_s.sub(RottaPickup::LEGACY_SUFFIX, '').strip
    end

    # Without a pickup date the label cannot be saved: say it in the timeline.
    def warn_missing_date(conversation)
      return if conversation.rotta_archived?

      verb = contract['state'] == 'signed' ? 'assinado' : 'enviado'
      conversation.messages.create!(
        account_id: conversation.account_id, inbox_id: conversation.inbox_id, message_type: :activity,
        content: "Contrato #{verb} sem data de coleta no hub: informe a data em Clientes Fechados."
      )
    end
  end
end
