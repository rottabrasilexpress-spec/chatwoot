# The calendar's own record of a closed move: which helpers were already hired,
# every change of its dates and what the AI read in the conversation. The dates
# themselves live in RottaPickup.
class RottaMovePlan < ApplicationRecord
  PLACES = %w[origin destination].freeze
  LOG_LIMIT = 40
  DATE_FIELDS = { 'pickup' => [:starts_on, :ends_on], 'delivery' => [:delivery_on, nil] }.freeze

  belongs_to :conversation

  def self.for(conversation)
    find_or_create_by!(conversation_id: conversation.id)
  end

  # Called by RottaPickup.save_for! with the dates before and after. origin:
  # { source: 'person' | 'ai' | 'hub' | 'contract', by:, quote:, message_id: },
  # with pickup: or delivery: for what belongs to only one of them.
  # The savepoint keeps a problem here from undoing the date that was saved.
  def self.log_dates!(conversation, before, after, origin)
    entries = date_entries(before, after, origin.to_h.compact)
    return [] if entries.empty?

    transaction(requires_new: true) do
      plan = self.for(conversation)
      watch = plan.watch
      # A date set by a person wins over everything said up to now.
      requests = plan.requests.except(*entries.pluck('kind'))
      watch = watch.merge('requests' => requests, 'scanned_id' => conversation.messages.maximum(:id)) if origin.to_h[:source] == 'person'
      plan.update!(date_log: (plan.date_log + entries).last(LOG_LIMIT), watch: watch)
    end
    entries
  rescue ActiveRecord::ActiveRecordError => e
    Rails.logger.warn("[Rotta::Calendar] date log conversation=#{conversation.display_id} error=#{e.class}")
    []
  end

  def self.date_entries(before, after, origin)
    DATE_FIELDS.filter_map do |kind, (first, last)|
      old = [before[first], last && before[last]].map { |day| day&.iso8601 }
      new = [after[first], last && after[last]].map { |day| day&.iso8601 }
      next if old == new

      detail = origin.except(:pickup, :delivery).merge(origin[kind.to_sym].to_h)
      { 'id' => SecureRandom.hex(6), 'at' => Time.current.iso8601, 'kind' => kind, 'from' => old.first, 'from_end' => old.last,
        'to' => new.first, 'to_end' => new.last }.merge(detail.stringify_keys).compact
    end
  end

  # Days waiting for a person: { 'pickup' => {...}, 'delivery' => {...} }.
  def requests
    watch['requests'].to_h
  end

  # The days the pickup and the delivery really happened, once somebody says so.
  def mark_done!(days)
    update!(watch: watch.merge('done' => watch['done'].to_h.merge(days.transform_values(&:iso8601)))) if days.any?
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
end
