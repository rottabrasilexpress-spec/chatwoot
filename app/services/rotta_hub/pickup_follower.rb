# Keeps the dates shown in the chat equal to the hub's when they are corrected
# there (a contract made again with another day). Only dates that were the
# hub's own follow it: the ones an agent chose apart from the hub stay.
module RottaHub
  class PickupFollower
    def initialize(contact, old_dates, new_dates)
      @contact = contact
      @old_pickup, @old_delivery = days(old_dates)
      @new_pickup, @new_delivery = days(new_dates)
    end

    # Returns the pickup it moved, or nil when there was nothing to follow.
    def follow!
      return if @old_pickup.nil? || @new_pickup.nil? || @new_pickup < RottaPickup.today
      return if [@old_pickup, @old_delivery] == [@new_pickup, @new_delivery]

      conversation = mirrored_conversation
      return unless conversation

      pickup = conversation.with_lock { move(conversation) if mirrors?(conversation) }
      return unless pickup

      pickup.broadcast_schedule_change
      note(conversation)
      pickup
    end

    private

    def days(dates)
      dates.to_h.values_at('collection_date', 'delivery_date').map { |value| RottaPickup.parse_date(value) }
    end

    def mirrored_conversation
      @contact.conversations.joins(:inbox).where.not(inboxes: { channel_type: 'Channel::Email' })
              .order(last_activity_at: :desc).limit(Notes::RECENT_CONVERSATIONS).find { |conversation| mirrors?(conversation) }
    end

    def mirrors?(conversation)
      labels = conversation.label_list
      return false if labels.exclude?(RottaPickup::CLOSED_LABEL) || labels.include?(RottaPickup::FINISHED_LABEL)

      pickup = conversation.rotta_pickup
      pickup.present? && pickup.starts_on == @old_pickup && pickup.ends_on.nil? && [nil, @old_delivery].include?(pickup.delivery_on)
    end

    def move(conversation)
      current = conversation.rotta_pickup
      delivery = @new_delivery || current.delivery_on
      delivery = nil if delivery && delivery < @new_pickup
      RottaPickup.save_for!(conversation, starts_on: @new_pickup.iso8601, ends_on: nil, delivery_on: delivery&.iso8601, note: current.note,
                                         origin: { source: 'hub' })
    end

    def note(conversation)
      changes = [change('Coleta', @old_pickup, @new_pickup), change('Entrega', @old_delivery, @new_delivery)].compact
      conversation.messages.create!(
        account_id: conversation.account_id, inbox_id: conversation.inbox_id, message_type: :activity,
        content: "Hub Rotta · #{changes.join(' · ')}"
      )
    end

    def change(name, old_day, new_day)
      return if new_day.nil? || old_day == new_day

      text = "#{name} agora em #{new_day.strftime('%d/%m/%Y')}"
      old_day ? "#{text} (antes #{old_day.strftime('%d/%m/%Y')})" : text
    end
  end
end
