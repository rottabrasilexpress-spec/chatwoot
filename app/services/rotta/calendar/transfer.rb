# Takes the calendar's record from the chat's table to Supabase, once: copies
# every row, reads them back and compares one by one. Only when all of them are
# equal does the calendar start using Supabase. Nothing is erased here.
class Rotta::Calendar::Transfer
  FLAG = 'ROTTA_CALENDAR_MOVED'.freeze
  Record = Rotta::Calendar::LocalTable::Record

  class << self
    # Kept in the database: a Redis that starts empty must not send the calendar
    # back to the old table.
    def done?
      Rotta::Calendar::Store.configured? && InstallationConfig.find_by(name: FLAG)&.value.present?
    end

    def call
      return if done? || !Rotta::Calendar::Store.configured?

      new.call
    end
  end

  def initialize(store: Rotta::Calendar::Store.new)
    @store = store
  end

  # The table is closed for writing meanwhile: nobody saves a date in between.
  def call
    count = 0
    Record.transaction do
      Record.connection.execute("LOCK TABLE #{Record.quoted_table_name} IN SHARE ROW EXCLUSIVE MODE")
      rows = Record.order(:id).map { |record| record.attributes.slice('conversation_id', 'helpers', 'date_log', 'watch') }
      count = rows.size
      # Nobody reads the copy yet: one left by an attempt that failed is replaced.
      rows.each_slice(100) { |slice| @store.insert(slice, overwrite: true) }
      copied = @store.rows(rows.pluck('conversation_id'))
      wrong = rows.reject { |row| copied[row['conversation_id']]&.slice(*row.keys) == row }
      raise Rotta::Calendar::Store::Error, "#{wrong.size} de #{count} registros não conferem no Supabase." if wrong.any?

      InstallationConfig.create!(name: self.class::FLAG, value: Time.current.iso8601, locked: true)
    end
    Rails.logger.info("[Rotta::Calendar] record moved to Supabase rows=#{count}")
    count
  end
end
