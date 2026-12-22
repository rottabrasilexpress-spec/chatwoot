# A signed contract closes the move: "Clientes Fechados" goes on the client's
# conversation with the dates of the contract, the same way an agent does it
# by hand (rule approved on 22/12/2026, after a signed client stayed without
# the label the day before the pickup).
#
# It runs once per signature, so a label an agent takes off stays off.
module RottaHub
  class ClosedLabel
    CLOSED = RottaPickup::CLOSED_LABEL
    FINISHED = RottaPickup::FINISHED_LABEL
    AUTOMATION_KEY = 'contract_closed'.freeze
    # The follow-up flow keeps writing to the client while a sales stage is
    # on. KELVIN stays (a quote is still waiting) and so does Caio Atenção,
    # which only a person removes.
    SALES_STAGES = (
      Rotta::AutomaticLabels::Processor::CONTACT_STAGES +
      Rotta::AutomaticLabels::Processor::BUDGET_STAGES + %w[emitir-contrato] - %w[kelvin]
    ).freeze

    def initialize(contact, freight_id)
      @contact = contact
      @account = contact.account
      @freight = Array(TrailStore.value_for(contact)&.dig('freights')).find { |freight| freight['id'] == freight_id }
    end

    # Returns the outcome: 'applied', the reason it was skipped, or nil when
    # there is nothing to do.
    def apply!
      return unless contract['state'] == 'signed'

      conversation = target_conversation
      return if conversation.nil? || handled?

      pickup = nil
      outcome = conversation.with_lock do
        reason = skip_reason(conversation)
        pickup = save_pickup(conversation) unless reason
        reason ||= 'sem_data' unless pickup
        apply_labels(conversation) unless reason
        record(conversation, reason)
        reason || 'applied'
      end

      pickup&.broadcast_schedule_change
      warn_missing_date(conversation) if outcome == 'sem_data'
      outcome
    end

    private

    def contract
      @freight.to_h.dig('docs', 'contract').to_h
    end

    def event_key
      "contract:#{contract['envelope_id'].presence || @freight['id']}:closed_label"
    end

    def handled?
      RottaAutomaticLabelLog.exists?(account: @account, event_key: event_key)
    end

    # The WhatsApp conversation in use; an archived one only when the client
    # has no other. E-mail conversations never take the label.
    def target_conversation
      list = conversations.to_a
      list.find { |conversation| !conversation.rotta_archived? } || list.first
    end

    def conversations
      @conversations ||= @contact.conversations.joins(:inbox).where.not(inboxes: { channel_type: 'Channel::Email' })
                                 .order(last_activity_at: :desc).limit(Notes::RECENT_CONVERSATIONS)
    end

    def skip_reason(conversation)
      return 'ja_fechado' if conversations.any? { |item| item.label_list.include?(CLOSED) } || conversation.label_list.include?(CLOSED)
      # Signed after the move was already concluded: it must not come back.
      return 'ja_finalizado' if conversation.label_list.include?(FINISHED) && !upcoming?

      nil
    end

    def upcoming?
      pickup_on = RottaPickup.parse_date(@freight['collection_date'])
      pickup_on.present? && pickup_on >= RottaPickup.today
    end

    # Dates an agent already set for this move win over the contract; the ones
    # left from an earlier move do not.
    def save_pickup(conversation)
      current = conversation.rotta_pickup || RottaPickup.from_name(conversation)
      if current && (current.ends_on || current.starts_on) >= RottaPickup.today
        return current if current.persisted?

        return RottaPickup.save_for!(conversation, starts_on: current.starts_on.iso8601, ends_on: current.ends_on&.iso8601)
      end

      starts_on = RottaPickup.parse_date(@freight['collection_date'])
      return unless starts_on

      delivery_on = RottaPickup.parse_date(@freight['delivery_date'])
      delivery_on = nil if delivery_on && delivery_on < starts_on
      RottaPickup.save_for!(conversation, starts_on: starts_on.iso8601, ends_on: nil, delivery_on: delivery_on&.iso8601)
    end

    def apply_labels(conversation)
      kept = conversation.label_list.to_a.reject do |label|
        slug = Rotta::AutoProfileJob.canonical(label)
        (SALES_STAGES + Rotta::AutomaticLabels::Processor::ARCHIVED_LABELS + [FINISHED]).include?(slug)
      end
      conversation.rotta_pickup_confirmed = true
      conversation.update_labels(kept | [CLOSED])
    ensure
      conversation.rotta_pickup_confirmed = false
    end

    def record(conversation, reason)
      RottaAutomaticLabelLog.create!(
        account: @account, conversation: conversation, automation_key: AUTOMATION_KEY, event_key: event_key,
        status: reason ? 'skipped' : 'applied',
        metadata: { 'freight_id' => @freight['id'], 'reason' => reason, 'labels' => conversation.label_list.to_a }.compact
      )
    end

    # Without a pickup date the label cannot be saved: say it in the timeline.
    def warn_missing_date(conversation)
      return if conversation.rotta_archived?

      conversation.messages.create!(
        account_id: conversation.account_id, inbox_id: conversation.inbox_id, message_type: :activity,
        content: 'Contrato assinado sem data de coleta no hub: informe a data em Clientes Fechados.'
      )
    end
  end
end
