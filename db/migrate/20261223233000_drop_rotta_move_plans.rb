# The calendar's record lives in Supabase now (Rotta::Calendar::Store). The old
# table goes away only after Rotta::Calendar::Transfer copied it and compared
# every row, which is what this setting says.
class DropRottaMovePlans < ActiveRecord::Migration[7.1]
  def up
    moved = select_value("SELECT 1 FROM installation_configs WHERE name = 'ROTTA_CALENDAR_MOVED' LIMIT 1")
    return say('calendar record not moved yet: table kept') unless moved

    drop_table :rotta_move_plans, if_exists: true
  end

  def down
    raise ActiveRecord::IrreversibleMigration
  end
end
