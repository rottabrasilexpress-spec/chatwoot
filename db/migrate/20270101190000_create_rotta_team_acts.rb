# What the team did and when they were here. The master is never written down.
# The database refuses to change or erase a line. See Rotta::Team::Activity.
class CreateRottaTeamActs < ActiveRecord::Migration[7.1]
  def up
    create_table :rotta_team_acts do |t|
      t.bigint :account_id, null: false
      t.bigint :user_id, null: false
      t.datetime :at, null: false
      t.string :kind, null: false
      t.bigint :conversation_id
      t.string :customer
      t.bigint :message_id
      t.jsonb :detail, null: false, default: {}
      t.string :device
    end
    add_index :rotta_team_acts, [:user_id, :at]

    create_table :rotta_team_shifts do |t|
      t.bigint :account_id, null: false
      t.bigint :user_id, null: false
      t.datetime :started_at, null: false
      t.datetime :seen_at, null: false
    end
    add_index :rotta_team_shifts, [:user_id, :seen_at]

    execute <<~SQL.squish
      CREATE FUNCTION rotta_team_act_stays() RETURNS trigger LANGUAGE plpgsql AS
      $f$ BEGIN RAISE EXCEPTION 'The record of the team does not change'; END $f$
    SQL
    execute 'CREATE TRIGGER rotta_team_act_stays BEFORE UPDATE OR DELETE ON rotta_team_acts FOR EACH ROW EXECUTE FUNCTION rotta_team_act_stays()'
  end

  def down
    drop_table :rotta_team_acts
    drop_table :rotta_team_shifts
    execute 'DROP FUNCTION rotta_team_act_stays()'
  end
end
