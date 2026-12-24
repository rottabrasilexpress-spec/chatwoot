# One client, one WhatsApp conversation. The messages reach the chat through the
# UAZAPI integration, which asks for a new conversation whenever it does not
# find the one in use: a slow answer was enough to put the same client twice in
# the list (24/12/2026). A new one is now only opened for who has none, and a
# twin that was already born goes back into the original.
class Rotta::TwinConversations
  # Only what was born by mistake a moment ago, never two old conversations.
  RECENT = 2.days
  SETTLED = 2.minutes
  MAX_MESSAGES = 60
  # UAZAPI may still write to the number of the twin.
  REMEMBERED = 90.days
  MOVED = %w[Message DeletedMessageContent UazapiWebhookDelivery RottaAutomaticLabelLog Call].freeze

  class << self
    def whatsapp?(inbox)
      inbox.present? && inbox.channel_type == 'Channel::Api' && inbox.account_id == ENV.fetch('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').to_i
    end

    # The conversation the client already has there, the one in use first.
    def current(contact, inbox)
      return unless contact && whatsapp?(inbox)

      Conversation.where(account_id: inbox.account_id, inbox_id: inbox.id, contact_id: contact.id).order(last_activity_at: :desc, id: :asc).first
    end

    # A conversation by its number, or the one it was joined to.
    def locate!(account, number)
      account.conversations.find_by(display_id: number) ||
        account.conversations.find_by!(display_id: Redis::Alfred.get(key(account, number)))
    end

    def join_recent(account)
      twins(account).sum do |twin|
        new(twin).join! ? 1 : 0
      rescue StandardError => e
        Rails.logger.error("[Rotta::TwinConversations] conversation=#{twin.display_id} #{e.class} #{e.message.first(160)}")
        0
      end
    end

    def key(account, number)
      "rotta:joined_conversation:#{account.id}:#{number}"
    end

    private

    def twins(account)
      older = <<~SQL.squish
        EXISTS (SELECT 1 FROM conversations older WHERE older.account_id = conversations.account_id AND older.inbox_id = conversations.inbox_id
        AND older.contact_id = conversations.contact_id AND older.id < conversations.id)
      SQL
      account.conversations.joins(:inbox).where(inboxes: { channel_type: 'Channel::Api' })
             .where(created_at: RECENT.ago..SETTLED.ago).where(older).order(:id).to_a
    end
  end

  def initialize(twin)
    @twin = twin
  end

  # The messages change place, then the empty conversation goes away. All or
  # nothing: whatever fails leaves both as they were.
  def join!
    return false unless self.class.whatsapp?(@twin.inbox)

    kept = original
    return false if kept.nil? || !plain?

    Conversation.transaction do
      kept.lock!
      @twin.lock!
      move_to(kept)
      @twin = Conversation.find(@twin.id)
      raise ActiveRecord::Rollback if @twin.messages.exists?

      remember(kept)
      @twin.destroy!
    end
    return false unless @twin.destroyed?

    kept.reload.dispatch_conversation_updated_event if kept.respond_to?(:dispatch_conversation_updated_event)
    Rails.logger.info("[Rotta::TwinConversations] #{@twin.display_id} joined to #{kept.display_id}")
    true
  end

  private

  def original
    Conversation.where(account_id: @twin.account_id, inbox_id: @twin.inbox_id, contact_id: @twin.contact_id)
                .where(id: ...@twin.id).order(last_activity_at: :desc).first
  end

  # Nobody has worked on it yet: no label, no pickup date, only some messages.
  def plain?
    @twin.label_list.empty? && @twin.rotta_pickup.nil? && @twin.messages.count <= MAX_MESSAGES
  end

  def move_to(kept)
    # rubocop:disable Rails/SkipsModelValidations
    MOVED.filter_map(&:safe_constantize).each do |model|
      next unless model.table_exists? && model.column_names.include?('conversation_id')

      model.where(conversation_id: @twin.id).update_all(conversation_id: kept.id)
    end
    kept.update_columns(last_activity_at: [kept.last_activity_at, @twin.last_activity_at].compact.max, updated_at: Time.current)
    # rubocop:enable Rails/SkipsModelValidations
  end

  def remember(kept)
    Redis::Alfred.set(self.class.key(@twin.account, @twin.display_id), kept.display_id.to_s, ex: REMEMBERED.to_i)
  end
end
