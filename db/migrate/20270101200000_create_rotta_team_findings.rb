# What the AI noticed in the messages the team wrote. See Rotta::Team::Auditor.
class CreateRottaTeamFindings < ActiveRecord::Migration[7.1]
  def change
    create_table :rotta_team_findings do |t|
      t.bigint :account_id, null: false
      t.bigint :user_id, null: false
      t.bigint :conversation_id, null: false
      t.string :customer
      t.bigint :message_id, null: false
      t.datetime :at, null: false
      t.string :kind, null: false
      t.string :weight, null: false, default: 'low'
      t.string :summary, null: false
      t.string :reason
      t.string :suggestion
      t.string :excerpt
      # What the master said of it: right or wrong, and why.
      t.string :verdict
      t.string :comment
      t.datetime :judged_at
      t.timestamps
    end
    add_index :rotta_team_findings, [:message_id, :kind], unique: true
    add_index :rotta_team_findings, [:user_id, :at]

    create_table :rotta_team_read_marks do |t|
      t.bigint :user_id, null: false
      t.bigint :conversation_id, null: false
      t.bigint :message_id, null: false
    end
    add_index :rotta_team_read_marks, [:user_id, :conversation_id], unique: true
  end
end
