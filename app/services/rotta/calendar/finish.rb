# From "Clientes Fechados" to "Finalizados". The AI already marks the delivery
# and each payment as it reads them in the conversation; once both are complete
# the team is asked, and one click changes the label. Nothing moves on its own.
#
# A delivery nobody confirmed is only asked about when everything is paid and
# its day has passed: the click then says it was delivered.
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
  def self.of(conversation, freight:, delivery_on:, delivered:)
    return unless delivered || (delivery_on && delivery_on < RottaPickup.today)

    contact = conversation.contact
    money = freight && RottaHub::Payments.new(contact, freight['id']).summary
    paid = money.present? && money['stages'].any? && money['stages'].all? { |stage| stage['paid'] }
    other = other_move?(contact, freight)
    { ready: paid && !other, delivered: delivered, delivery_on: delivery_on, paid: paid, total: money&.dig('total'), remaining: money&.dig('remaining'),
      parcels: money && money['stages'].size, paid_parcels: money && money['stages'].count { |stage| stage['paid'] },
      contract: freight&.dig('docs', 'contract', 'state'), inventory: freight&.dig('docs', 'inventory', 'state'),
      other_move: other, attention: conversation.label_list.include?(ATTENTION) }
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

    RottaMovePlan.for(conversation).mark_done!({ 'delivery' => card[:delivery_on] },
                                               proof: { 'delivery' => { 'by' => @user.name, 'at' => Time.current.iso8601, 'finish' => true } })
  end

  # A delivery somebody told in the conversation stays: only the click's goes.
  def take_delivery_back(conversation)
    plan = RottaMovePlan.for(conversation)
    return unless plan.proof('delivery').to_h['finish']

    plan.not_done!('delivery')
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
