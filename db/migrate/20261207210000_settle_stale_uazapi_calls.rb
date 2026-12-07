# Until RottaUazapiCallEventService understood Uazapi's call events, every
# WhatsApp call received through Uazapi stayed "ringing" forever, so old calls
# kept a ringing bubble and an "Atender" button in the chat. Their real outcome
# was never recorded, so they are closed as "completed" with end_reason
# "outcome_unknown" (shown as "Chamada encerrada", without a duration).
class SettleStaleUazapiCalls < ActiveRecord::Migration[7.1]
  def up
    stale = <<~SQL.squish
      SELECT calls.id FROM calls
      INNER JOIN inboxes ON inboxes.id = calls.inbox_id
      WHERE calls.provider = 1 AND calls.status = 'ringing'
        AND inboxes.channel_type = 'Channel::Api'
        AND calls.created_at < NOW() - INTERVAL '10 minutes'
    SQL

    execute <<~SQL.squish
      UPDATE messages
      SET content_attributes = jsonb_set(COALESCE(content_attributes::jsonb, '{}'::jsonb),
                                         '{data,status}', '"completed"'::jsonb, true)::json,
          updated_at = NOW()
      WHERE id IN (SELECT message_id FROM calls WHERE id IN (#{stale}) AND message_id IS NOT NULL)
        AND (content_attributes::jsonb ? 'data')
    SQL

    execute <<~SQL.squish
      UPDATE calls SET status = 'completed', end_reason = 'outcome_unknown', updated_at = NOW()
      WHERE id IN (#{stale})
    SQL
  end

  def down; end
end
