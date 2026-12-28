# The calendar of pickups and deliveries: the moves of a period, the helpers the
# team still has to hire and the date changes. See Rotta::Calendar.
class Api::V1::Accounts::RottaCalendarController < Api::V1::Accounts::BaseController
  MAX_DAYS = 400
  READ_DAYS = 10
  MAX_NOTICES = 40
  NAMES_OF_KIND = %w[pickup delivery].freeze
  DATE_FIELDS = [:starts_on, :ends_on, :delivery_on].freeze

  rescue_from RottaMovePlan::Unavailable, with: :record_unavailable

  before_action :set_conversation, only: [:show, :crew, :done, :finish, :signature, :dates, :undo, :answer, :read, :reading]

  def index
    today = RottaPickup.today
    first = RottaPickup.parse_date(params[:from]) || (today - 60)
    last = [RottaPickup.parse_date(params[:to]) || (today + 180), first + MAX_DAYS].min
    render json: { day: today, from: first, to: last, moves: moves.between(first, last) }
  end

  # One move: the windows of the documents show the days the calendar knows.
  def show
    render_move
  end

  # Everything the team is asked on any screen: who is still to be hired, the
  # moves that can go to "Finalizados" and the signatures still missing.
  def alerts
    render json: helper_alerts.call.merge(day: RottaPickup.today, finish: finishing.rows, signatures: signatures.rows)
  end

  def later
    input = params.permit(items: [:id, :place, :role, :days], notices: [:id, :kind, :level])
    helper_alerts.later!(Array(input[:items]))
    Array(input[:notices]).first(MAX_NOTICES).each { |notice| quiet(notice[:kind].to_s, notice[:id].to_i, notice[:level].to_s) }
    head :no_content
  end

  # "Já contratei" (or taking it back) for the helpers of one place, or for who
  # takes the furniture apart and puts it together there.
  def crew
    key, needed = needed_at(params[:place].to_s)
    return refuse('Este cliente não tem ajudantes nem montagem nesse local.') if needed.blank?

    hired = needed.merge('by' => current_user.name, 'by_id' => current_user.id, 'at' => Time.current.iso8601)
    RottaMovePlan.for(@conversation).change! do |plan|
      { helpers: hired? ? plan.helpers.merge(key => hired) : plan.helpers.except(key) }
    end
    @conversation.rotta_pickup&.broadcast_schedule_change
    render_move
  end

  # "Já foi coletado", "Já foi entregue", or taking it back. When the calendar
  # had a later day it happened today, and the date changes with it.
  def done
    kind = params[:kind].to_s
    card = on_calendar? ? moves.card(@conversation) : nil
    day = card&.dig({ 'pickup' => :starts_on, 'delivery' => :delivery_on }[kind])
    return refuse('Este cliente está sem essa data no calendário.') if day.nil?
    return take_back(kind) unless flag(:done)

    today = RottaPickup.today
    return refuse('A coleta está para depois de hoje. Mude a data dela primeiro.') if kind == 'delivery' && card[:starts_on] > today

    happened_today(kind) if day > today
    RottaMovePlan.for(@conversation).mark_done!({ kind => [day, today].min }, proof: { kind => { 'by' => current_user.name, 'at' => Time.current.iso8601 } })
    @conversation.rotta_pickup&.broadcast_schedule_change
    render_move
  end

  # "Finalizar": Clientes Fechados becomes Finalizados. finished: false takes it back.
  def finish
    flag(:finished) ? finishing.finish!(@conversation) : finishing.reopen!(@conversation)
    render_move
  rescue Rotta::Calendar::Finish::NotReady
    refuse('Algo mudou nesta mudança. Confira a entrega, os pagamentos e a etiqueta antes de tentar de novo.', :conflict)
  end

  # "Parar de cobrar" the signature of one document, for the whole team.
  # stopped: false takes it back.
  def signature
    doc = params[:doc].to_s
    envelope_id = params[:envelope_id].to_s
    return refuse('Não achei esse documento. Atualize a página e tente de novo.') unless Rotta::Calendar::Signatures::DOCS.include?(doc) && envelope_id.present?

    if flag(:stopped)
      Rotta::Calendar::Signatures.stop!(@conversation, doc, envelope_id, by: current_user.name)
    else
      Rotta::Calendar::Signatures.resume!(@conversation, doc)
    end
    head :no_content
  end

  def dates
    pickup = @conversation.with_lock do
      current = @conversation.rotta_pickup || RottaPickup.from_name(@conversation)
      next unless on_calendar? && same_dates?(current)

      wanted = params.permit(*DATE_FIELDS).to_h.symbolize_keys
      RottaPickup.save_for!(@conversation, wanted.merge(note: current&.note))
    end
    return refuse('As datas mudaram enquanto você editava. Confira e tente de novo.', :conflict) unless pickup

    pickup.broadcast_schedule_change
    render_move
  end

  def undo
    entries = Rotta::Calendar::DateChange.new(@conversation).undo!(Array(params[:entry_ids]).first(4), by: current_user.name)
    return refuse('Essa data já mudou de novo. Confira no calendário.', :conflict) if entries.empty?

    render_move
  end

  # A day waiting for a person, who accepts it or lets it go.
  def answer
    plan = RottaMovePlan.for(@conversation)
    request = plan.requests[params[:kind].to_s]
    return refuse('Esse pedido já foi respondido.', :conflict) unless request && request['message_id'].to_i == params[:message_id].to_i

    accept_request(request) if accepted?
    plan.change! do
      { watch: plan.watch.merge('requests' => plan.requests.except(request['kind']),
                                'dismissed' => plan.dismissed_with(request['kind'], request['message_id'])) }
    end
    @conversation.rotta_pickup&.broadcast_schedule_change
    render_move
  end

  # "Ler a conversa": the AI reads the last days again and, when it finds
  # another day, leaves it as a suggestion. It listens to the voice notes too,
  # which takes longer than a request may: the screen comes back for the answer.
  # dry_run only tells what it found; whole reads the move from its pickup on, to
  # find whether it was collected and delivered (Rotta::Calendar::Review).
  def read
    days = (params[:days].presence || READ_DAYS).to_i.clamp(1, READ_DAYS)
    Rotta::MoveReadJob.start(@conversation, days: days, dry_run: flag(:dry_run), whole: flag(:whole))
    render json: { reading: true }, status: :accepted
  end

  def reading
    result = Rotta::MoveReadJob.result(@conversation)
    return render json: { reading: true }, status: :accepted if result && result['reading']
    return refuse('A IA não respondeu agora. Tente de novo em instantes.', :failed_dependency) if result.nil? || result['error']
    return render json: result if result['dry_run']

    render_move(found: result['found'])
  end

  private

  def set_conversation
    @conversation = Current.account.conversations.find_by!(display_id: params[:id])
    authorize @conversation, :show?
  end

  def moves
    @moves ||= Rotta::Calendar::Moves.new(Current.account, current_user)
  end

  def helper_alerts
    Rotta::Calendar::HelperAlerts.new(Current.account, current_user, moves: moves)
  end

  def finishing
    @finishing ||= Rotta::Calendar::Finish.new(Current.account, current_user, moves: moves)
  end

  def signatures
    Rotta::Calendar::Signatures.new(Current.account, current_user, moves: moves)
  end

  def quiet(kind, id, level)
    if kind == 'finish'
      conversation = Current.account.conversations.find_by(display_id: id)
      time = Rotta::Calendar::Finish.pause_for(conversation && moves.card(conversation)&.dig(:delivery_on))
    end
    time ||= Rotta::Calendar::Signatures.pause_for(level) if Rotta::Calendar::Signatures::DOCS.include?(kind)
    Rotta::Calendar::Snooze.new(Current.account, current_user).set(kind, id, time) if time
  end

  def on_calendar?
    @conversation.label_list.intersect?(Rotta::Calendar::Moves::LABELS)
  end

  # What the move needs in that place, under the key it is kept with.
  def needed_at(place)
    return unless RottaMovePlan::PLACES.include?(place) && on_calendar?

    card = moves.card(@conversation)
    if params[:role] == 'fitter'
      items = card&.dig(:fitters, place, :items)
      return [Rotta::Calendar::Fitters.key(place), items.present? ? { 'items' => items } : nil]
    end
    count = card&.dig(:helpers, place, :count)
    [place, count&.positive? ? { 'count' => count } : nil]
  end

  def happened_today(kind)
    Rotta::Calendar::DateChange.new(@conversation).apply!({ kind => [RottaPickup.today] }, origin: { source: 'person', by: current_user.name, done: true })
  end

  def take_back(kind)
    RottaMovePlan.for(@conversation).not_done!(kind)
    @conversation.rotta_pickup&.broadcast_schedule_change
    render_move
  end

  def hired?
    flag(:hired)
  end

  def accepted?
    flag(:accept)
  end

  def flag(name)
    ActiveModel::Type::Boolean.new.cast(params[name]) || false
  end

  # The screen was showing these dates: somebody else's change is not undone.
  def same_dates?(current)
    expected = params.permit(expected: DATE_FIELDS)[:expected]
    current.present? && expected.present? && DATE_FIELDS.all? { |field| current[field].to_s == expected[field].to_s }
  end

  # as: the person says it is the pickup or the delivery when the AI was in
  # doubt. 'feita': it already happened on that day.
  def accept_request(request)
    kind = NAMES_OF_KIND.include?(params[:as]) ? params[:as] : request['kind']
    first, last = request.values_at('date', 'until').map { |value| RottaPickup.parse_date(value) }
    # A range is one single day for the delivery: the last one is the safe one.
    first, last = [last || first, nil] if kind == 'delivery'
    done = request['reason'] == 'feita'
    Rotta::Calendar::DateChange.new(@conversation).apply!(
      { kind => [first, last] },
      origin: { source: 'person', by: current_user.name, quote: request['quote'], message_id: request['message_id'], done: done || nil }
    )
    RottaMovePlan.for(@conversation).mark_done!({ kind => first }, proof: { kind => request.slice('quote', 'said_by', 'audio', 'message_id', 'at').merge('by' => current_user.name) }) if done
  end

  def render_move(extra = {})
    conversation = Current.account.conversations.find(@conversation.id)
    render json: { move: moves.card(conversation) }.merge(extra)
  end

  def record_unavailable(error)
    Rails.logger.warn("[Rotta::Calendar] #{error.message}")
    refuse('O calendário não conseguiu salvar agora. Tente de novo em instantes.', :failed_dependency)
  end

  def refuse(message, status = :unprocessable_entity)
    render json: { error: message }, status: status
  end
end
