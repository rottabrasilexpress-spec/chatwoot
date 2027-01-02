# "Integração": how far each new person of the team went. See Rotta::Team::Training.
class CreateRottaTrainings < ActiveRecord::Migration[7.1]
  def change
    create_table :rotta_trainings do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      # Where the person is: "chapter" or "chapter:page".
      t.string :step
      t.jsonb :done, null: false, default: []
      # { chapter => { seconds, misses } }, to see where people need help.
      t.jsonb :stats, null: false, default: {}
      t.integer :score
      t.integer :total
      # How many times the lead asked for it.
      t.integer :runs, null: false, default: 1
      t.datetime :started_at
      t.datetime :finished_at
      t.timestamps
    end
    add_index :rotta_trainings, [:user_id, :account_id], unique: true
  end
end
