# The calendar's own record of a closed move: which helpers were already hired,
# every change of its dates and what the AI read in the conversation. The dates
# themselves live in RottaPickup. It is kept in Supabase (Rotta::Calendar::Store).
class RottaMovePlan
  PLACES = %w[origin destination].freeze
  LOG_LIMIT = 40
  DISMISSED_LIMIT = 30
  DATE_FIELDS = { 'pickup' => [:starts_on, :ends_on], 'delivery' => [:delivery_on, nil] }.freeze
  SAVE_ATTEMPTS = 4
  Unavailable = Rotta::Calendar::Store::Error

  attr_reader :conversation_id, :helpers, :date_log, :watch, :version

  class << self
    # The record as it is now; a new one when the move has none yet.
    def for(conversation)
      attempts = 0
      begin
        row = keeper.rows([conversation.id])[conversation.id]
        return new(row) if row

        keeper.insert([blank_row(conversation.id)])
        Rotta::Calendar::RecentRows.forget!
        new(keeper.rows([conversation.id]).fetch(conversation.id))
      rescue Rotta::Calendar::Store::Conflict
        retry if (attempts += 1) < SAVE_ATTEMPTS
        raise
      end
    end

    # nil when the move has none yet.
    def find(conversation)
      load([conversation])[conversation.id]
    end

    # { conversation_id => plan }. When Supabase does not answer, what it said
    # last: the calendar goes on showing the helpers already hired.
    # recent: what it answered in the last minutes will do (lists and notices).
    def load(conversations, recent: false)
      ids = conversations.map(&:id)
      return {} if ids.empty?

      rows = recent ? Rotta::Calendar::RecentRows.fetch(ids) { |missing| ask(missing) } : ask(ids)
      rows.transform_values { |row| new(row) }
    rescue Unavailable => e
      Rails.logger.warn("[Rotta::Calendar] #{e.message}")
      Rotta::Calendar::LastKnown.rows(ids).transform_values { |row| new(row) }
    end

    def ask(ids)
      keeper.rows(ids).tap { |rows| Rotta::Calendar::LastKnown.save(rows) }
    end

    def blank_row(conversation_id)
      { 'conversation_id' => conversation_id, 'helpers' => {}, 'date_log' => [], 'watch' => {} }
    end

    def keeper
      Rotta::Calendar::Store.new
    end

    # Called by RottaPickup.save_for! with the dates before and after. origin:
    # { source: 'person' | 'ai' | 'hub' | 'contract', by:, quote:, message_id: },
    # with pickup: or delivery: for what belongs to only one of them.
    # The date is already saved: a log that could not be written goes later.
    def log_dates!(conversation, before, after, origin)
      entries = date_entries(before, after, origin.to_h.compact)
      return [] if entries.empty?

      # A date set by a person wins over everything said up to now.
      scanned_id = conversation.messages.maximum(:id) if origin.to_h[:source] == 'person'
      begin
        self.for(conversation).add_entries!(entries, scanned_id: scanned_id)
      rescue Unavailable => e
        Rails.logger.warn("[Rotta::Calendar] date log conversation=#{conversation.display_id} #{e.message}")
        Rotta::PlanLogJob.set(wait: Rotta::PlanLogJob::WAIT).perform_later(conversation.id, entries, scanned_id)
      end
      entries
    end

    def date_entries(before, after, origin)
      DATE_FIELDS.filter_map do |kind, (first, last)|
        old = [before[first], last && before[last]].map { |day| day&.iso8601 }
        new = [after[first], last && after[last]].map { |day| day&.iso8601 }
        next if old == new

        detail = origin.except(:pickup, :delivery).merge(origin[kind.to_sym].to_h)
        { 'id' => SecureRandom.hex(6), 'at' => Time.current.iso8601, 'kind' => kind, 'from' => old.first, 'from_end' => old.last,
          'to' => new.first, 'to_end' => new.last }.merge(detail.stringify_keys).compact
      end
    end
  end

  def initialize(row)
    take(row)
  end

  # Reads the record again, asks the block what to save and saves it. When
  # somebody saved in between, once more over what they left: the block may run
  # again, so it only calculates. nil saves nothing.
  def change!
    attempts = 0
    begin
      take(self.class.keeper.rows([conversation_id])[conversation_id] || raise(Unavailable, 'O registro do Calendário não foi encontrado.'))
      fields = yield(self)
      if fields
        take(self.class.keeper.update(conversation_id, version, fields))
        Rotta::Calendar::RecentRows.forget!
      end
    rescue Rotta::Calendar::Store::Conflict
      retry if (attempts += 1) < SAVE_ATTEMPTS
      raise
    end
    self
  end

  # The same entry never enters twice.
  def add_entries!(entries, scanned_id: nil)
    change! do
      fresh = entries.reject { |entry| date_log.any? { |item| item['id'] == entry['id'] } }
      next if fresh.empty?

      watched = scanned_id ? watch.merge('requests' => requests.except(*fresh.pluck('kind')), 'scanned_id' => scanned_id) : watch
      { date_log: (date_log + fresh).last(LOG_LIMIT), watch: watched }
    end
  end

  # Days waiting for a person: { 'pickup' => {...}, 'delivery' => {...} }.
  def requests
    watch['requests'].to_h
  end

  # The days the pickup and the delivery really happened, once somebody says so,
  # and the sentence that proves it: { 'delivery' => { 'quote' =>, 'by' => } }.
  def mark_done!(days, proof: {})
    return if days.empty?

    change! do
      { watch: watch.merge('done' => watch['done'].to_h.merge(days.transform_values(&:iso8601)),
                           'proof' => watch['proof'].to_h.except(*days.keys).merge(proof)) }
    end
  end

  # A person took it back: the same sentence does not mark it again.
  def not_done!(kind)
    change! do
      { watch: watch.merge('done' => watch['done'].to_h.except(kind), 'proof' => watch['proof'].to_h.except(kind),
                           'dismissed' => dismissed_with(kind, proof(kind).to_h['message_id'])) }
    end
  end

  # Sentences a person already answered: "delivery:123".
  def dismissed?(kind, message_id)
    Array(watch['dismissed']).include?("#{kind}:#{message_id}")
  end

  def dismissed_with(kind, message_id)
    (Array(watch['dismissed']) + [message_id && "#{kind}:#{message_id}"].compact).last(DISMISSED_LIMIT)
  end

  def proof(kind)
    watch['proof'].to_h[kind]
  end

  # The last message the reading of the whole move got to.
  def reviewed_id
    watch['reviewed_id'].to_i
  end

  def reviewed_on
    watch['reviewed_on']
  end

  # Only while the calendar still shows that day.
  def done?(kind, day)
    day.present? && watch['done'].to_h[kind] == day.iso8601
  end

  def scanned_id
    watch['scanned_id'].to_i
  end

  # The last time a person chose this date: older messages do not change it.
  def set_by_person_at(kind)
    entry = date_log.reverse.find { |item| item['kind'] == kind && item['source'] == 'person' }
    entry && Time.zone.parse(entry['at'])
  end

  private

  def take(row)
    @conversation_id, @helpers, @date_log, @watch, @version = row.values_at('conversation_id', 'helpers', 'date_log', 'watch', 'version')
  end
end
