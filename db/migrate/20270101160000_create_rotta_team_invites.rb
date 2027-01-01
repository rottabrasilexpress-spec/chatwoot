# Who was called to the team by WhatsApp. The link, the code and the password are
# never stored: only a mark that proves them. See Rotta::Team::Invites.
class CreateRottaTeamInvites < ActiveRecord::Migration[7.1]
  def change
    create_table :rotta_team_invites do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.string :phone, null: false
      t.string :mark, null: false, index: { unique: true }
      t.string :status, null: false, default: 'sent'
      t.string :delivery, null: false, default: 'sending'
      t.bigint :created_by_id, null: false
      t.datetime :expires_at, null: false
      t.datetime :opened_at
      t.string :name
      t.string :email
      t.string :password_digest
      t.string :code_mark
      t.datetime :code_at
      t.integer :attempts, null: false, default: 0
      t.integer :codes, null: false, default: 0
      t.datetime :asked_at
      t.bigint :decided_by_id
      t.datetime :decided_at
      t.bigint :user_id
      t.timestamps
    end
    # One open invite for each number.
    add_index :rotta_team_invites, [:account_id, :phone], unique: true, where: "status IN ('sent','code','asked')",
                                                          name: 'index_rotta_team_invites_open'
  end
end
