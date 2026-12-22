class CreateRottaAiMemories < ActiveRecord::Migration[7.0]
  def change
    create_table :rotta_ai_memories do |t|
      t.references :account, null: false, foreign_key: true
      t.references :user, foreign_key: { on_delete: :nullify }
      t.string :kind, null: false
      t.string :title, null: false
      t.text :body, null: false
      t.boolean :active, null: false, default: true
      t.jsonb :source, null: false, default: {}
      t.timestamps
    end

    add_index :rotta_ai_memories, [:account_id, :active, :kind], name: 'index_rotta_ai_memories_on_account_active_kind'
  end
end
