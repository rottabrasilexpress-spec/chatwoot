# The moves the calendar shows: every closed or concluded client with a pickup
# date, each one with what the team needs at a glance (who, where, helpers,
# services, papers). "Finalizados" counts too: some still have to be delivered.
# RottaPickup.over says when a move leaves.
class Rotta::Calendar::Moves
  LABELS = [RottaPickup::CLOSED_LABEL, RottaPickup::FINISHED_LABEL].freeze
  PROFILE_KEYS = %w[rotta_move_profile rottaMoveProfile].freeze
  LOG_SHOWN = 12
  # How long "a entrega já foi feita?" waits for an answer.
  HAPPENED_DAYS = 15
  # A concluded move without messages for this long has nothing left to deliver.
  QUIET = 120.days

  def initialize(account, user)
    @account = account
    @user = user
  end

  # Moves with a pickup or a delivery between the two days; the closed ones that
  # still lack the delivery day always come, so they can be completed.
  def between(first, last)
    cards(first).select do |move|
      pending = move[:stage] == 'closed' && move[:delivery_on].nil?
      pending || overlaps?(move, first, last)
    end
  end

  # Every move the notices look at: all the closed clients, and the concluded
  # ones somebody still writes to. Read once for all the notices.
  def recent
    cards(RottaPickup.today)
  end

  def card(conversation, plan = RottaMovePlan.find(conversation))
    pickup = conversation.rotta_pickup || RottaPickup.from_name(conversation)
    return unless pickup

    contact = conversation.contact
    profile = profile_of(contact)
    freight = Rotta::Calendar::FreightDates.find(contact, pickup)
    delivery_on, delivery_source = Rotta::Calendar::FreightDates.delivery(pickup, freight)
    finished = !closed?(conversation)
    fitters = Rotta::Calendar::Fitters.new(profile, plan).to_h
    outcome = Rotta::Calendar::Outcome.new(pickup: pickup, delivery_on: delivery_on, plan: plan, finished: finished)
    signing = Rotta::Calendar::Signatures.of(contact, freight, finished: finished)
    finish = finished ? nil : Rotta::Calendar::Finish.of(conversation, freight: freight, delivery_on: delivery_on, delivered: outcome.to_h['delivery'].present?,
                                                                          loaded_on: pickup.ends_on || pickup.starts_on)
    {
      id: conversation.display_id, contact_id: contact.id, name: RottaHub::ClosedLabel.plain_name(contact), phone: contact.phone_number,
      photo: contact.avatar_url.presence, stage: finished ? 'finished' : 'closed',
      starts_on: pickup.starts_on, ends_on: window_end(pickup), delivery_on: delivery_on, delivery_source: delivery_source, note: pickup.note,
      origin: text(profile['origin']), destination: text(profile['destination']),
      origin_address: text(profile['origin_address']), destination_address: text(profile['destination_address']),
      agreed: text(profile['collection_window']), helpers: Rotta::Calendar::HelperCrew.new(profile, plan).to_h,
      fitters: fitters, services: { disassembly: fitters['origin'][:items], assembly: fitters['destination'][:items] },
      freight: freight && papers(freight), log: plan ? plan.date_log.last(LOG_SHOWN).reverse : [], requests: outcome.over? ? [] : open_requests(plan, pickup),
      done: outcome.to_h.transform_values(&:present?), done_by: outcome.to_h.compact, over: outcome.over?, proof: proofs(plan, outcome),
      signing: signing, finish: finish
    }
  end

  private

  def cards(first)
    @cards ||= {}
    @cards[first] ||= begin
      found = conversations(first - QUIET)
      plans = RottaMovePlan.load(found, recent: true)
      found.filter_map { |conversation| card(conversation, plans[conversation.id]) }
    end
  end

  def conversations(active_since)
    scope = @account.conversations.tagged_with(LABELS, any: true)
    closed = @account.conversations.tagged_with(RottaPickup::CLOSED_LABEL).select(:id)
    scope = scope.where(id: closed).or(scope.where(last_activity_at: active_since.beginning_of_day..))
    unless @account.account_users.find_by!(user: @user).administrator?
      scope = scope.where(inbox_id: @user.inboxes.select(:id)).or(scope.where(team_id: @user.teams.select(:id)))
    end
    scope = scope.where.not(id: RottaPickup.over.select(:conversation_id))
    scope.includes(:rotta_pickup, { taggings: :tag }, contact: { avatar_attachment: :blob }).to_a.uniq
  end

  def closed?(conversation)
    conversation.labels_for_display.include?(RottaPickup::CLOSED_LABEL)
  end

  def overlaps?(move, first, last)
    return true if move[:starts_on] <= last && (move[:ends_on] || move[:starts_on]) >= first

    # On the road during the whole period: the trip view still draws it.
    move[:delivery_on].present? && move[:starts_on] <= last && move[:delivery_on] >= first
  end

  def window_end(pickup)
    pickup.ends_on if pickup.ends_on && pickup.ends_on > pickup.starts_on
  end

  def profile_of(contact)
    return RottaHub::NewMove.calendar_profile(contact) if RottaHub::NewMove.current(contact)

    PROFILE_KEYS.map { |key| contact.custom_attributes.to_h[key] }.find { |value| value.is_a?(Hash) } || {}
  end

  def text(value)
    value.to_s.squish.presence if value.is_a?(String)
  end

  def papers(freight)
    stages = Array(freight.dig('payments', 'stages'))
    { id: freight['id'], code: freight['code'], collection_date: freight['collection_date'], delivery_date: freight['delivery_date'],
      docs: freight['docs'].to_h.transform_values { |doc| doc.to_h['state'] }, paid: stages.count { |stage| stage['paid'] }, stages: stages.size }
  end

  # The sentence behind each "Coletado" and "Entregue" that somebody said.
  def proofs(plan, outcome)
    outcome.to_h.select { |_, by| by == 'said' }.keys.index_with { |kind| plan.proof(kind) }.compact
  end

  # What the client asked for or the AI was not sure about, until its day passes.
  def open_requests(plan, pickup)
    today = RottaPickup.today
    plan&.requests.to_h.values.select do |request|
      now = request['kind'] == 'delivery' ? pickup.delivery_on : pickup.starts_on
      oldest = request['reason'] == 'feita' ? today - HAPPENED_DAYS : today
      (request['until'] || request['date']) >= oldest.iso8601 && (now&.iso8601 != request['date'] || request['until'].present?)
    end
  end
end
