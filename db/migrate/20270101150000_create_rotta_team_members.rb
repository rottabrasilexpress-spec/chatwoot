# The people who answer customers and are not administrators. Without an active
# row here an ordinary account reaches nothing. See Rotta::Team::Access.
class CreateRottaTeamMembers < ActiveRecord::Migration[7.1]
  def change
    create_table :rotta_team_members do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: { unique: true }
      t.string :status, null: false, default: 'active'
      t.string :phone
      # Only what was changed from the default of each permission.
      t.jsonb :permissions, null: false, default: {}
      t.datetime :paused_at
      t.jsonb :hours
      t.bigint :approved_by_id
      t.bigint :left_by_id
      t.datetime :left_at
      t.jsonb :left_details, null: false, default: {}
      t.timestamps
    end
  end
end
