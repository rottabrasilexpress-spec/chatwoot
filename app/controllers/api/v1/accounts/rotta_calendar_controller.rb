# The calendar of pickups and deliveries: the moves of a period, the helpers the
# team still has to hire and the date changes. See Rotta::Calendar.
class Api::V1::Accounts::RottaCalendarController < Api::V1::Accounts::BaseController
  MAX_DAYS = 400
  READ_DAYS = 10
  NAMES_OF_KIND = %w[pickup delivery].freeze
  DATE_FIELDS = [:starts_on, :ends_on, :delivery_on].freeze

  rescue_from RottaMovePlan::Unavailable, with: :record_unavailable

  before_action :set_conversation, only: [:crew, :dates, :undo, :answer, :read, :reading]

  def index
    today = RottaPickup.today
    first = RottaPickup.parse_date(params[:from]) || (today - 60)
    last = [RottaPickup.parse_date(params[:to]) || (today + 180), first + MAX_DAYS].min
    render json: { day: today, from: first, to: last, moves: moves.between(first, last) }
  end

  def alerts
    render json: helper_alerts.call.merge(day: RottaPickup.today)
  end

  def later
    helper_alerts.later!(Array(params.permit(items: [:id, :place, :days])[:items]))
    head :no_content
  end

  # "Já contratei" (or taking it back) for the helpers of one place.
  def crew
    place = params[:place].to_s
    count = place_count(place)
    return refuse('Este cliente não tem ajudantes nesse local.') unless count&.positive?

    hired = { 'count' => count, 'by' => current_user.name, 'by_id' => current_user.id, 'at' => Time.current.iso8601 }
    RottaMovePlan.for(@conversation).change! do |plan|
      { helpers: hired? ? plan.helpers.merge(place => hired) : plan.helpers.except(place) }
    end
    @conversation.rotta_pickup&.broadcast_schedule_change
    render_move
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
      dismissed = (Array(plan.watch['dismissed']) + ["#{request['kind']}:#{request['message_id']}"]).last(30)
      { watch: plan.watch.merge('requests' => plan.requests.except(request['kind']), 'dismissed' => dismissed) }
    end
    @conversation.rotta_pickup&.broadcast_schedule_change
    render_move
  end

  # "Ler a conversa": the AI reads the last days again and, when it finds
  # another day, leaves it as a suggestion. It listens to the voice notes too,
  # which takes longer than a request may: the screen comes back for the answer.
  # dry_run only tells what it found.
  def read
    days = (params[:days].presence || READ_DAYS).to_i.clamp(1, READ_DAYS)
    Rotta::MoveReadJob.start(@conversation, days: days, dry_run: ActiveModel::Type::Boolean.new.cast(params[:dry_run]) || false)
    render json: { reading: true }, status: :accepted
  end

  def reading
    result = Rotta::MoveReadJob.result(@conversation)
    return render json: { reading: true }, status: :accepted if result && result['reading']
    return refuse('A IA não respondeu agora. Tente de novo em instantes.', :bad_gateway) if result.nil? || result['error']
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
    Rotta::Calendar::HelperAlerts.new(Current.account, current_user)
  end

  def on_calendar?
    @conversation.label_list.intersect?(Rotta::Calendar::Moves::LABELS)
  end

  def place_count(place)
    return unless RottaMovePlan::PLACES.include?(place) && on_calendar?

    moves.card(@conversation)&.dig(:helpers, place, :count)
  end

  def hired?
    ActiveModel::Type::Boolean.new.cast(params[:hired])
  end

  def accepted?
    ActiveModel::Type::Boolean.new.cast(params[:accept])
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
    RottaMovePlan.for(@conversation).mark_done!(kind => first) if done
  end

  def render_move(extra = {})
    conversation = Current.account.conversations.find(@conversation.id)
    render json: { move: moves.card(conversation) }.merge(extra)
  end

  def record_unavailable(error)
    Rails.logger.warn("[Rotta::Calendar] #{error.message}")
    refuse('O calendário não conseguiu salvar agora. Tente de novo em instantes.', :service_unavailable)
  end

  def refuse(message, status = :unprocessable_entity)
    render json: { error: message }, status: status
  end
end
