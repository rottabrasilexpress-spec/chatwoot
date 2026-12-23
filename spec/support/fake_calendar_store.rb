# Rotta::Calendar::Store in memory, with the same rules: a row that exists stays
# as it is on insert, and update only takes the version it was read with.
class FakeCalendarStore
  attr_reader :saved

  def initialize
    @saved = {}
  end

  def rows(ids)
    saved.slice(*ids).transform_values(&:deep_dup)
  end

  def ids
    saved.keys
  end

  def insert(rows)
    rows.each { |row| saved[row['conversation_id']] ||= row.deep_dup.merge('version' => 0) }
  end

  def update(conversation_id, version, fields)
    row = saved.fetch(conversation_id)
    raise Rotta::Calendar::Store::Conflict, 'O registro mudou enquanto era salvo.' if row['version'] != version

    row.merge!(JSON.parse(fields.to_json), 'version' => version + 1).deep_dup
  end

  def delete(ids)
    ids.each { |id| saved.delete(id) }
  end
end
