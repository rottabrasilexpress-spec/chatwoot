# "Comunicados": what the master or the manager tells the team, and who read it.
# See Rotta::Announcements.
class CreateRottaAnnouncements < ActiveRecord::Migration[7.1]
  def change
    create_table :rotta_announcements do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :author, foreign_key: { to_table: :users, on_delete: :nullify }
      t.string :kind, null: false, default: 'notice'
      t.string :title, null: false
      t.text :body, null: false
      # The same click twice, or a lost answer, never sends it twice.
      t.uuid :request_id, null: false
      t.timestamps
    end
    add_index :rotta_announcements, [:account_id, :request_id], unique: true

    create_table :rotta_announcement_receipts do |t|
      t.references :announcement, null: false, foreign_key: { to_table: :rotta_announcements, on_delete: :cascade }, index: false
      t.references :user, null: false, foreign_key: { on_delete: :cascade }
      t.datetime :read_at
      t.timestamps
    end
    add_index :rotta_announcement_receipts, [:announcement_id, :user_id], unique: true, name: 'index_rotta_announcement_receipts_once'
  end
end
