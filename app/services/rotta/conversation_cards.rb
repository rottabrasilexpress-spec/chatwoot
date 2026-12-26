# What each card of a conversation list needs from the messages (the latest one,
# with its sender and files, and how many are unread), read for the whole page
# at once. The card used to ask the database on its own, some six times each.
#
# Nothing is kept between requests. If anything fails here, the cards are drawn
# as before, one by one.
class Rotta::ConversationCards
  Card = Struct.new(:latest_message, :unread_count)

  # The same rule as Message.non_activity_messages, for many conversations.
  LATEST_SQL = <<~SQL.squish.freeze
    SELECT latest.* FROM conversations
    CROSS JOIN LATERAL (
      SELECT messages.* FROM messages
      WHERE messages.conversation_id = conversations.id
        AND messages.account_id = conversations.account_id
        AND messages.message_type <> :activity
      ORDER BY messages.created_at DESC
      LIMIT 1
    ) latest
    WHERE conversations.id IN (:ids)
  SQL

  # The same rule, and the same limit of 10, as Conversation#unread_incoming_message_count.
  UNREAD_SQL = <<~SQL.squish.freeze
    SELECT conversations.id, unread.total FROM conversations
    CROSS JOIN LATERAL (
      SELECT COUNT(*) AS total FROM (
        SELECT 1 FROM messages
        WHERE messages.conversation_id = conversations.id
          AND messages.account_id = conversations.account_id
          AND messages.message_type = :incoming
          AND messages.created_at > COALESCE(conversations.agent_last_seen_at, '-infinity'::timestamp)
        LIMIT 10
      ) capped
    ) unread
    WHERE conversations.id IN (:ids)
  SQL

  def self.prepare(conversations)
    new(conversations.to_a).prepare
  rescue StandardError => e
    Rails.logger.warn("[Rotta::ConversationCards] #{e.class}: #{e.message.to_s.first(200)}")
  end

  def initialize(conversations)
    @conversations = conversations
  end

  def prepare
    return if @conversations.empty?

    messages = latest_messages
    unread = unread_counts
    link(messages)
    preload(messages.values)
    preload_bots
    # Last of all: a card is only trusted when everything above worked.
    @conversations.each { |conversation| conversation.rotta_card = Card.new(messages[conversation.id], unread.fetch(conversation.id, 0)) }
  end

  private

  def ids
    @ids ||= @conversations.map(&:id)
  end

  def latest_messages
    Message.find_by_sql([LATEST_SQL, { ids: ids, activity: Message.message_types[:activity] }]).index_by(&:conversation_id)
  end

  def unread_counts
    sql = Conversation.sanitize_sql_array([UNREAD_SQL, { ids: ids, incoming: Message.message_types[:incoming] }])
    Conversation.connection.select_rows(sql).to_h { |id, total| [id.to_i, total.to_i] }
  end

  # What the page already loaded is not read again for the message.
  def link(messages)
    @conversations.each do |conversation|
      contact = conversation.contact
      contact.association(:account).target = conversation.account if contact && contact.account_id == conversation.account_id
      message = messages[conversation.id]
      next unless message

      message.association(:conversation).target = conversation
      message.association(:inbox).target = conversation.inbox if message.inbox_id == conversation.inbox_id
      from_client = message.sender_type == 'Contact' && message.sender_id == conversation.contact_id
      message.association(:sender).target = contact if from_client && contact
    end
  end

  def preload(messages)
    load_into(messages, attachments: { file_attachment: :blob })
    others = messages.reject { |message| message.association(:sender).loaded? }
    load_into(others, :sender)
    others.filter_map(&:sender).uniq.group_by(&:class).each do |type, senders|
      load_into(senders, avatar_attachment: :blob) if type.reflect_on_association(:avatar_attachment)
    end
  end

  def preload_bots
    load_into(@conversations.select(&:assignee_agent_bot_id), assignee_agent_bot: { avatar_attachment: :blob })
  end

  def load_into(records, associations)
    ActiveRecord::Associations::Preloader.new(records: records, associations: associations).call if records.any?
  end
end
