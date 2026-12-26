# TODO: Move this into models jbuilder
# Currently the file there is used only for search endpoint.
# Everywhere else we use conversation builder in partials folder

json.meta do
  json.sender do
    json.partial! 'api/v1/models/contact', formats: [:json], resource: conversation.contact
  end
  json.channel conversation.inbox.try(:channel_type)
  if conversation.assigned_entity.is_a?(AgentBot)
    json.assignee do
      json.partial! 'api/v1/models/agent_bot_slim', formats: [:json], resource: conversation.assigned_entity
    end
    json.assignee_type 'AgentBot'
  elsif conversation.assigned_entity&.account
    json.assignee do
      json.partial! 'api/v1/models/agent', formats: [:json], resource: conversation.assigned_entity
    end
    json.assignee_type 'User'
  end
  if conversation.team.present?
    json.team do
      json.partial! 'api/v1/models/team', formats: [:json], resource: conversation.team
    end
  end
  json.hmac_verified conversation.contact_inbox&.hmac_verified
end

json.id conversation.display_id
# In the lists the whole page was read at once (Rotta::ConversationCards).
latest_message = if conversation.rotta_card
                   conversation.rotta_card.latest_message
                 else
                   conversation.messages.where(account_id: conversation.account_id)
                               .non_activity_messages.includes(attachments: { file_attachment: :blob }).first
                 end
# Shared across the cards of one list render: the same agents and contacts
# send most latest messages, so their payloads are built once per request.
@rotta_sender_payloads ||= {}
latest_message&.sender_payload_cache = @rotta_sender_payloads
latest_message_data = latest_message && (Current.user.is_a?(User) ? latest_message.agent_push_event_data : latest_message.push_event_data)
json.messages latest_message_data ? [latest_message_data] : []

json.account_id conversation.account_id
json.uuid conversation.uuid
json.additional_attributes conversation.additional_attributes
json.agent_last_seen_at conversation.agent_last_seen_at.to_i
json.assignee_last_seen_at conversation.assignee_last_seen_at.to_i
json.can_reply conversation.can_reply?
json.contact_last_seen_at conversation.contact_last_seen_at.to_i
json.custom_attributes conversation.custom_attributes
json.inbox_id conversation.inbox_id
labels = conversation.labels_for_display
json.labels labels
if labels.include?(RottaPickup::CLOSED_LABEL)
  pickup = conversation.rotta_pickup || RottaPickup.from_name(conversation)
  json.rotta_pickup pickup.conversation_dates if pickup
end
json.muted conversation.muted?
json.snoozed_until conversation.snoozed_until
json.status conversation.status
json.created_at conversation.created_at.to_i
json.updated_at conversation.updated_at.to_f
json.timestamp conversation.last_activity_at.to_i
json.first_reply_created_at conversation.first_reply_created_at.to_i
# The latest message payload already counted this conversation's unread
# messages in this request; reuse it instead of running the query twice.
json.unread_count latest_message_data&.dig(:conversation, :unread_count) || conversation.unread_incoming_message_count
json.last_activity_at conversation.last_activity_at.to_i
json.priority conversation.priority
json.waiting_since conversation.waiting_since.to_i.to_i
sla_applicable = conversation.account.feature_enabled?('sla') && (!conversation.respond_to?(:sla_applicable?) || conversation.sla_applicable?)
json.sla_policy_id sla_applicable ? conversation.sla_policy_id : nil
json.partial! 'enterprise/api/v1/conversations/partials/conversation', conversation: conversation if ChatwootApp.enterprise?
