# Moves the pickup or the delivery of a closed client on behalf of the AI, a
# person or an undo, always through RottaPickup, with the line in the
# conversation and the pop-up on every open dashboard.
class Rotta::Calendar::DateChange
  CHANGED_EVENT = 'rotta_calendar.date_changed'.freeze
  NAMES = { 'pickup' => 'Coleta', 'delivery' => 'Entrega' }.freeze

  def initialize(conversation)
    @conversation = conversation
  end

  # days: { 'pickup' => [day, last day of the window or nil], 'delivery' => [day] },
  # one of them or both. Returns the log entries of what changed; empty when the
  # dates were already those.
  def apply!(days, origin:)
    move(origin) do |pickup|
      first, last = days['pickup']
      delivery, = days['delivery']
      delivery ||= first ? later_delivery(pickup, last || first, first) : pickup.delivery_on
      first ? { starts_on: first, ends_on: last, delivery_on: delivery } : { delivery_on: delivery }
    end
  end

  # Back to what it was, only while the change is still the one in force. The
  # pickup and the delivery that moved together go back together.
  def undo!(entry_ids, by:)
    ids = Array(entry_ids).map(&:to_s)
    changes = RottaMovePlan.for(@conversation).date_log.select { |item| ids.include?(item['id']) && !item['undone'] && in_force?(item) }
    return [] if changes.empty?

    entries = move({ source: 'person', by: by, undo_of: changes.pluck('id') }) { changes.map { |entry| days_before(entry) }.reduce(:merge) }
    mark_undone(changes.pluck('id')) if entries.any?
    entries
  end

  # Line in the timeline, only for the team, and the pop-up with "Desfazer".
  def announce(entries)
    return if entries.empty?

    @conversation.messages.create!(
      account_id: @conversation.account_id, inbox_id: @conversation.inbox_id, message_type: :activity,
      content: "Calendário · #{entries.map { |entry| sentence(entry) }.join(' · ')}#{reason(entries.first)}"
    )
    ActionCableBroadcastJob.perform_later(
      ["account_#{@conversation.account_id}"], CHANGED_EVENT,
      { account_id: @conversation.account_id, conversation_id: @conversation.display_id, contact_id: @conversation.contact_id,
        contact_name: RottaHub::ClosedLabel.plain_name(@conversation.contact), photo: @conversation.contact.avatar_url.presence, changes: entries }
    )
  end

  private

  def move(origin)
    pickup = nil
    before = nil
    @conversation.with_lock do
      current = @conversation.rotta_pickup || RottaPickup.from_name(@conversation)
      next if current.nil?

      before = current.conversation_dates
      wanted = { starts_on: current.starts_on, ends_on: current.ends_on, delivery_on: current.delivery_on }.merge(yield(current))
      next if wanted.all? { |field, day| before[field] == day }

      pickup = RottaPickup.save_for!(@conversation, wanted.transform_values { |day| day&.iso8601 }.merge(note: current.note, origin: origin))
    end
    return [] unless pickup

    @conversation.association(:rotta_pickup).reset
    pickup.broadcast_schedule_change
    logged(before, pickup, origin)
  end

  def logged(before, pickup, origin)
    count = RottaMovePlan.date_entries(before, pickup.conversation_dates, origin).size
    RottaMovePlan.for(@conversation).reload.date_log.last(count)
  end

  # A pickup pushed past the delivery takes the delivery along, with the same
  # number of days on the road.
  def later_delivery(pickup, last_day, first_day)
    delivery = pickup.delivery_on
    return delivery if delivery.nil? || delivery >= last_day

    delivery + (first_day - pickup.starts_on)
  end

  def in_force?(entry)
    pickup = @conversation.rotta_pickup
    return false unless pickup

    now = entry['kind'] == 'delivery' ? [pickup.delivery_on] : [pickup.starts_on, pickup.ends_on]
    now.map { |day| day&.iso8601 } == entry.values_at('to', 'to_end').first(now.size)
  end

  def days_before(entry)
    first, last = entry.values_at('from', 'from_end').map { |value| RottaPickup.parse_date(value) }
    entry['kind'] == 'delivery' ? { delivery_on: first } : { starts_on: first, ends_on: last }
  end

  def mark_undone(ids)
    plan = RottaMovePlan.for(@conversation)
    plan.with_lock do
      plan.update!(date_log: plan.date_log.map { |item| ids.include?(item['id']) ? item.merge('undone' => true) : item })
    end
  end

  def sentence(entry)
    now = day_text(entry['to'], entry['to_end'])
    return happened(entry, now) if entry['done']
    return "#{NAMES[entry['kind']]} sem data" if now.nil?

    old = day_text(entry['from'], entry['from_end'])
    "#{NAMES[entry['kind']]} agora em #{now}#{" (antes #{old})" if old}"
  end

  def happened(entry, day)
    old = day_text(entry['from'], entry['from_end'])
    "#{NAMES[entry['kind']]} feita em #{day}#{" (no calendário estava #{old})" if old}"
  end

  def reason(entry)
    return '' if entry['quote'].blank?

    said_by = entry['said_by'].presence || entry['by'].presence
    who = said_by && (said_by == 'cliente' ? ', do cliente' : ", de #{said_by}")
    " · a IA #{entry['audio'] ? 'ouviu no áudio' : 'leu na conversa'}#{who}: “#{entry['quote'].squish.truncate(120)}”"
  end

  def day_text(first, last)
    return if first.blank?

    [first, last].compact.uniq.map { |day| Date.iso8601(day).strftime('%d/%m/%Y') }.join(' a ')
  end
end
