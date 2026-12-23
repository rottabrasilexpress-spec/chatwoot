# Daily clean-up of archived clients (Rotta).
#
# A contact is deleted (with its conversations, messages and attachments) when:
# - every one of its conversations is resolved and carries the "arquivado" label;
# - none of them carries "clientes-fechados";
# - it has no freight linked in the hub (custom_attributes.rotta_hub.linked);
# - the client has not written for SILENCE_PERIOD (no incoming message since).
#
# Until DRY_RUN_UNTIL it only records who would be deleted (REPORT_KEY).
# Deletions are logged by id only, never with client data.
#
# The report and the log live in Redis: Rails.cache is a folder on disk, and the
# job runs in another container than the one that answers the screen.
class RottaArchivedConversationRetentionJob < ApplicationJob
  queue_as :housekeeping

  SILENCE_PERIOD = 60.days
  DAILY_LIMIT = 50
  DRY_RUN_UNTIL = '2026-12-23T23:59:59-03:00'.freeze
  REPORT_KEY = 'rotta:archived_cleanup:report:v1'.freeze
  LOG_KEY = 'rotta:archived_cleanup:log:v1'.freeze
  LOG_SIZE = 1000
  ARCHIVED = '(^|,)(\\[[0-9]+\\] |[0-9]+-)?arquivados?(,|$)'.freeze
  CLOSED = '(^|,)(\\[[0-9]+\\] |[0-9]+-)?clientes?-fechados?(,|$)'.freeze

  def self.report
    JSON.parse(Redis::Alfred.get(REPORT_KEY).presence || 'null')
  end

  def self.log
    JSON.parse(Redis::Alfred.get(LOG_KEY).presence || '[]')
  end

  def perform(dry_run: nil)
    dry_run = Time.current <= Time.zone.parse(DRY_RUN_UNTIL) if dry_run.nil?
    cutoff = Time.current - SILENCE_PERIOD
    contacts = candidates(cutoff).to_a
    entries = contacts.map { |contact| entry_for(contact) }

    write_report(dry_run, entries)
    return if dry_run

    contacts.each { |contact| delete(contact) }
  end

  def candidates(cutoff)
    account_id = rotta_account_id
    conversations = Conversation.where(account_id: account_id)
    archived_contact_ids = conversations.where(status: :resolved)
                                        .where('cached_label_list ~* ?', ARCHIVED)
                                        .distinct.pluck(:contact_id)
    return Contact.none if archived_contact_ids.empty?

    blocking = conversations.where('conversations.contact_id = contacts.id').where(
      "conversations.status <> :resolved OR NOT (COALESCE(conversations.cached_label_list, '') ~* :archived) " \
      "OR COALESCE(conversations.cached_label_list, '') ~* :closed",
      resolved: Conversation.statuses[:resolved], archived: ARCHIVED, closed: CLOSED
    )
    recent_incoming = Message.where(sender_type: 'Contact')
                             .where('messages.sender_id = contacts.id')
                             .where('messages.created_at >= ?', cutoff)

    Contact.where(account_id: account_id, id: archived_contact_ids)
           .where('contacts.created_at < ?', cutoff)
           .where("COALESCE(contacts.custom_attributes->'rotta_hub'->>'linked', 'false') <> 'true'")
           .where('NOT EXISTS (?)', blocking.select(1))
           .where('NOT EXISTS (?)', recent_incoming.select(1))
           .order(:id)
           .limit(DAILY_LIMIT)
  end

  private

  def entry_for(contact)
    last_incoming = Message.where(account_id: contact.account_id, sender_type: 'Contact', sender_id: contact.id)
                           .maximum(:created_at)
    {
      'contact_id' => contact.id,
      'conversation_ids' => contact.conversations.pluck(:id),
      'last_incoming_at' => last_incoming&.iso8601
    }
  end

  def delete(contact)
    contact_id = contact.id
    conversation_ids = contact.conversations.pluck(:id)
    contact.destroy!
    Rails.logger.info("[Rotta cleanup] deleted contact=#{contact_id} conversations=#{conversation_ids.join(',')}")
    append_log('contact_id' => contact_id, 'conversation_ids' => conversation_ids, 'deleted_at' => Time.current.iso8601)
  rescue StandardError => e
    Rails.logger.error("[Rotta cleanup] failed contact=#{contact_id}: #{e.class}: #{e.message}")
  end

  def write_report(dry_run, entries)
    Redis::Alfred.set(REPORT_KEY, {
      'generated_at' => Time.current.iso8601,
      'dry_run' => dry_run,
      'count' => entries.size,
      'contacts' => entries
    }.to_json)
    Rails.logger.info("[Rotta cleanup] #{dry_run ? 'dry-run' : 'live'} candidates=#{entries.size}")
  end

  def append_log(entry)
    Redis::Alfred.set(LOG_KEY, (self.class.log + [entry]).last(LOG_SIZE).to_json)
  end

  def rotta_account_id
    ENV.fetch('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').to_i
  end
end

RottaArchivedConversationRetentionJob.prepend_mod_with('RottaArchivedConversationRetentionJob')
