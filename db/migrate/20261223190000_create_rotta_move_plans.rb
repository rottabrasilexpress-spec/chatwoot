# What the calendar keeps about a closed move besides its dates: helpers already
# hired, the log of date changes and how far the AI has read. A table of its own,
# so the dates keep working while the servers are being replaced.
class CreateRottaMovePlans < ActiveRecord::Migration[7.1]
  def change
    create_table :rotta_move_plans do |t|
      t.references :conversation, null: false, index: { unique: true }, foreign_key: { on_delete: :cascade }
      t.jsonb :helpers, null: false, default: {}
      t.jsonb :date_log, null: false, default: []
      t.jsonb :watch, null: false, default: {}
      t.timestamps
    end
  end
end
