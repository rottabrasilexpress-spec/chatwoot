# From "Clientes Fechados" to "Finalizados". The AI already marks the delivery
# and each payment as it reads them in the conversation; once both are complete
# the team is asked, and one click changes the label. Nothing moves on its own.
#
# The last parcel paid asks at once, even with the delivery still ahead on the
# calendar (Kelvin, 28/12/2026), as long as the move was already loaded. The
# click then says it was delivered.
class Rotta::Calendar::Finish
  CLOSED = RottaPickup::CLOSED_LABEL
  FINISHED = RottaPickup::FINISHED_LABEL
  ATTENTION = 'caio-atencao'.freeze
  AUTOMATION_KEY = 'move_finished'.freeze
  NOT_YET = 20.hours
  LIMIT = 20
  # The move is not ready any more, or somebody already changed the label.
  class NotReady < StandardError; end

  # What the question shows for one move, nil while it is still on the way.
  def self.of(conversation, freight:, delivery_on:, delivered:, loaded_on: nil)
    contact = conversation.contact
    money = freight && RottaHub::Payments.new(contact, freight['id']).summary
    paid = money.present? && money['stages'].any? && money['stages'].all? { |stage| stage['paid'] }
    today = RottaPickup.today
    return unless delivered || (delivery_on && delivery_on < today) || (paid && loaded_on && loaded_on <= today)

    other = other_move?(contact, freight)
    { ready: paid && !other, delivered: delivered, delivery_on: delivery_on, paid: paid, total: money&.dig('total'), remaining: money&.dig('remaining'),
      paid_on: paid ? money['stages'].filter_map { |stage| stage['paid_at'].to_s[0, 10].presence }.max : nil,
      parcels: money && money['stages'].size, paid_parcels: money && money['stages'].count { |stage| stage['paid'] },
      contract: freight&.dig('docs', 'contract', 'state'), inventory: freight&.dig('docs', 'inventory', 'state'),
      other_move: other, attention: conversation.label_list.include?(ATTENTION) }
  end

  # "Ainda não" with the delivery ahead: nothing to ask before its day passes.
  def self.pause_for(delivery_on)
    return NOT_YET unless delivery_on && delivery_on > RottaPickup.today

    [(delivery_on + 1).in_time_zone(RottaPickup::TIME_ZONE) + 8.hours - Time.current, NOT_YET].max
  end

  # The same client closed another move that is still to come.
  def self.other_move?(contact, freight)
    RottaHub::Payments.freights(contact).any? do |item|
      item['id'] != freight.to_h['id'] && item['status'] == 'active' && item.dig('docs', 'contract', 'state') == 'signed' && RottaHub::Payments.open?(item)
    end
  end
  private_class_method :other_move?

  def initialize(account, user, moves:)
    @account = account
    @user = user
    @moves = moves
  end

  def rows
    ready = @moves.recent.select { |move| move.dig(:finish, :ready) && !snooze.on?('finish', move[:id]) }
    ready.sort_by { |move| [move[:finish][:delivered] ? 0 : 1, move[:finish][:delivery_on].to_s] }.first(LIMIT).map do |move|
      move.slice(:id, :contact_id, :name, :photo, :origin, :destination, :starts_on, :signing, :finish)
          .merge(proof: move[:proof]['delivery'], freight_id: move[:freight][:id])
    end
  end

  # The click. Everything is checked again: the screen may be minutes old.
  def finish!(conversation)
    raise NotReady unless @moves.card(conversation)&.dig(:finish, :ready)

    confirm_delivery(conversation)
    change_labels(conversation, take: CLOSED, put: FINISHED, reason: 'finished')
  end

  # "Desfazer". The person who took it back is not asked again right away, and
  # the delivery this same click confirmed is taken back with it.
  def reopen!(conversation)
    take_delivery_back(conversation)
    change_labels(conversation, take: FINISHED, put: CLOSED, reason: 'reopened')
    snooze.set('finish', conversation.display_id, NOT_YET)
  end

  private

  def snooze
    @snooze ||= Rotta::Calendar::Snooze.new(@account, @user)
  end

  def confirm_delivery(conversation)
    card = @moves.card(conversation)
    return if card[:finish][:delivered]

    planned = card[:delivery_on]
    # Without a day the calendar has nothing to mark: the label says it.
    return if planned.nil?

    today = RottaPickup.today
    early = planned > today
    move_delivery(conversation, today) if early
    proof = { 'by' => @user.name, 'at' => Time.current.iso8601, 'finish' => true, 'planned' => (planned.iso8601 if early) }.compact
    RottaMovePlan.for(conversation).mark_done!({ 'delivery' => [planned, today].min }, proof: { 'delivery' => proof })
  end

  # A delivery somebody told in the conversation stays: only the click's goes.
  def take_delivery_back(conversation)
    plan = RottaMovePlan.for(conversation)
    proof = plan.proof('delivery').to_h
    return unless proof['finish']

    plan.not_done!('delivery')
    move_delivery(conversation, Date.iso8601(proof['planned']), done: false) if proof['planned']
  end

  def move_delivery(conversation, day, done: true)
    origin = { source: 'person', by: @user.name, done: done || nil }.compact
    Rotta::Calendar::DateChange.new(conversation).apply!({ 'delivery' => [day] }, origin: origin)
  end

  # Only this label changes; the others, Caio Atenção included, stay.
  def change_labels(conversation, take:, put:, reason:)
    @account.labels.find_by!(title: put)
    changed = conversation.with_lock do
      labels = conversation.label_list.to_a
      next false if labels.exclude?(take)

      conversation.rotta_pickup_confirmed = true
      conversation.update_labels((labels - [take]) | [put])
      record(conversation, reason)
      true
    end
    raise NotReady unless changed

    conversation.rotta_pickup&.broadcast_schedule_change
    announce(conversation, take: take, put: put, reason: reason)
  ensure
    conversation.rotta_pickup_confirmed = false
  end

  def record(conversation, reason)
    pickup = conversation.rotta_pickup || RottaPickup.from_name(conversation)
    log = RottaAutomaticLabelLog.find_or_initialize_by(account: @account, event_key: "move:#{conversation.display_id}:#{pickup&.starts_on}:finished_label")
    log.update!(conversation: conversation, automation_key: AUTOMATION_KEY, status: reason == 'finished' ? 'applied' : 'skipped',
                metadata: { 'by' => @user.name, 'at' => Time.current.iso8601, 'reason' => reason })
  end

  # The person who clicked already sees it on the card itself.
  def announce(conversation, take:, put:, reason:)
    contact = conversation.contact
    ActionCableBroadcastJob.perform_later(
      ["account_#{@account.id}"], RottaHub::ClosedLabel::UPDATED_EVENT,
      { account_id: @account.id, contact_id: contact.id, conversation_id: conversation.display_id, by_user_id: @user.id,
        contact_name: RottaHub::ClosedLabel.plain_name(contact), reason: reason, added: [put], removed: [take],
        kept: conversation.label_list.to_a & [ATTENTION] }
    )
  end
end
