# WhatsApp marks a name the phone has not saved with a leading "~"
# ("~Isabelle Sena"). Contact#prepare_name_attribute drops it from now on;
# this drops it from the names already saved. A name that is only "~" stays.
class RemoveWhatsappTildeFromContactNames < ActiveRecord::Migration[7.1]
  def up
    execute <<~SQL.squish
      UPDATE contacts
      SET name = regexp_replace(name, '^[~[:space:]]+', ''), updated_at = NOW()
      WHERE name LIKE '~%' AND regexp_replace(name, '^[~[:space:]]+', '') <> ''
    SQL
  end

  def down; end
end
