# The calendar's record as Supabase answered a moment ago, shared by everybody:
# the notices of every open screen ask for the same rows. Any change the chat
# saves (RottaMovePlan) turns the page: what was kept before is not read again.
# Without Redis, Supabase is asked every time, as before.
module Rotta::Calendar::RecentRows
  VERSION_KEY = 'rotta_calendar:rows_version'.freeze
  KEEP = 2.minutes.to_i

  module_function

  # { conversation_id => row }, only the ones that exist. The block gets the ids
  # that are not kept and returns their rows.
  def fetch(ids)
    version = quietly { Redis::Alfred.get(VERSION_KEY).to_i }
    kept = (version && quietly { read(ids, version) }) || {}
    missing = ids - kept.keys
    found = missing.empty? ? {} : yield(missing)
    quietly { write(missing, found, version) } if version && missing.any?
    kept.merge(found).compact
  end

  def forget!
    quietly { Redis::Alfred.incr(VERSION_KEY) }
  end

  # A row that does not exist is kept too, as null.
  def read(ids, version)
    values = Redis::Alfred.with { |redis| redis.mget(*ids.map { |id| key(id, version) }) }
    ids.zip(values).filter_map { |id, value| [id, JSON.parse(value)] if value }.to_h
  end

  def write(ids, rows, version)
    Redis::Alfred.pipelined do |pipeline|
      ids.each { |id| pipeline.set(key(id, version), JSON.generate(rows[id]), ex: KEEP) }
    end
  end

  def key(id, version)
    "rotta_calendar:row:#{version}:#{id}"
  end

  def quietly
    yield
  rescue Redis::BaseError, ConnectionPool::TimeoutError, JSON::ParserError => e
    Rails.logger.warn("[Rotta::Calendar] recent rows: #{e.class}")
    nil
  end
end
