# Who the master lets close "Novidades" without going through it.
class CreateRottaNewsSkips < ActiveRecord::Migration[7.1]
  def change
    create_table :rotta_news_skips do |t|
      t.references :account, null: false, foreign_key: { on_delete: :cascade }
      t.references :user, null: false, foreign_key: { on_delete: :cascade }, index: false
      t.timestamps
    end
    add_index :rotta_news_skips, [:user_id, :account_id], unique: true
  end
end
