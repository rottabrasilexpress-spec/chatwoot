# The chat's own table, where the calendar's record was before Supabase. Same
# calls as Rotta::Calendar::Store; the moment it was last saved is the version.
class Rotta::Calendar::LocalTable
  class Record < ApplicationRecord
    self.table_name = 'rotta_move_plans'
  end

  def rows(ids)
    Record.where(conversation_id: ids).to_h { |record| [record.conversation_id, row(record)] }
  end

  def insert(rows)
    while_open { rows.each { |item| Record.find_or_create_by!(conversation_id: item['conversation_id']) } }
  end

  def update(conversation_id, version, fields)
    while_open do
      record = Record.lock.find_by!(conversation_id: conversation_id)
      raise Rotta::Calendar::Store::Conflict, 'O registro mudou enquanto era salvo.' if record.updated_at != version

      record.update!(fields)
      row(record)
    end
  end

  private

  # Waits for a copy that is going on. Once it is done nothing is written here
  # any more: Conflict sends the caller to Supabase.
  def while_open
    Record.transaction do
      Record.connection.execute("LOCK TABLE #{Record.quoted_table_name} IN ROW EXCLUSIVE MODE")
      raise Rotta::Calendar::Store::Conflict, 'O Calendário acabou de mudar de banco.' if InstallationConfig.uncached { Rotta::Calendar::Transfer.done? }

      yield
    end
  end

  def row(record)
    { 'conversation_id' => record.conversation_id, 'helpers' => record.helpers, 'date_log' => record.date_log, 'watch' => record.watch,
      'version' => record.updated_at }
  end
end
