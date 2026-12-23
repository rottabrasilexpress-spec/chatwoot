# What Supabase answered last, for the minutes it does not answer: without it
# the calendar would ask again for helpers that were already hired.
module Rotta::Calendar::LastKnown
  KEY = 'rotta_calendar:last_known'.freeze
  KEEP = 3.days.to_i

  module_function

  def save(rows)
    Redis::Alfred.set(KEY, all.merge(rows).values.to_json, ex: KEEP) if rows.any?
  end

  def rows(ids)
    all.slice(*ids)
  end

  def all
    JSON.parse(Redis::Alfred.get(KEY).presence || '[]').index_by { |row| row['conversation_id'] }
  end
end
