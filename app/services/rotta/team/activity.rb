# What each person of the team did in the chat, in words, and the time they were
# here. Nothing of the master is written, so there is nothing to show anybody. The
# master reads everybody; the manager reads who answers customers, never himself.
module Rotta::Team::Activity
  ZONE = RottaTeamMember::ZONE
  BASE = Rotta::Team::Access::BASE
  # Without a sign for this long, coming back starts another shift.
  GAP = 150
  LIMIT = 1_500
  DOCUMENTS = { 'contract' => 'o contrato', 'service_order' => 'a ordem de serviço', 'inventory' => 'o inventário' }.freeze

  # controller#action => [kind, text]
  SIMPLE = {
    'conversations#mute' => ['customer', 'Silenciou a conversa'],
    'conversations#destroy' => ['warning', 'Apagou a conversa'],
    'contacts#create' => ['customer', 'Criou um contato'],
    'contacts#update' => ['customer', 'Mudou o cadastro ou o perfil da mudança'],
    'contacts#destroy' => ['warning', 'Apagou um contato'],
    'contacts#export' => ['warning', 'Exportou os contatos'],
    'conversations/messages#destroy' => ['warning', 'Apagou uma mensagem'],
    'conversations/messages#edit' => ['message', 'Editou uma mensagem'],
    'rotta_calendar#dates' => ['freight', 'Mudou as datas no calendário'],
    'rotta_calendar#crew' => ['freight', 'Marcou a equipe da mudança'],
    'rotta_calendar#done' => ['freight', 'Marcou coleta ou entrega'],
    'rotta_calendar#finish' => ['freight', 'Mexeu em Finalizados'],
    'rotta_hub#remind' => ['document', 'Enviou lembrete de assinatura'],
    'rotta_hub#cancel_document' => ['document', 'Cancelou um documento'],
    'rotta_hub#resend_document' => ['document', 'Reenviou um documento'],
    'rotta_hub#outside_signature' => ['document', 'Mexeu na marca de assinado por fora'],
    'rotta_hub#update_payment' => ['money', 'Mexeu nos pagamentos'],
    'rotta_hub#unlink_freight_driver' => ['freight', 'Tirou o motorista do frete'],
    'rotta_linked_quotes#link' => ['customer', 'Ligou duas pessoas da mesma mudança'],
    'rotta_linked_quotes#undo' => ['customer', 'Desfez a ligação entre duas pessoas'],
    'bulk_actions#create' => ['customer', 'Mudou várias conversas de uma vez']
  }.freeze
  OPERATIONS = { 'save' => 'Salvou os dados do frete', 'driver' => 'Ligou o motorista ao frete', 'new_move' => 'Começou um novo transporte',
                 'undo_move' => 'Desfez o novo transporte', 'clear' => 'Arquivou documentos para refazer', 'cancel_move' => 'Cancelou o frete',
                 'reactivate_move' => 'Reativou o frete', 'refund_move' => 'Registrou a devolução ao cliente' }.freeze
  MEMBER = { 'permissions' => 'Mudou as permissões de', 'pause' => 'Pausou ou liberou', 'hours' => 'Mudou o horário de', 'disconnect' => 'Desconectou',
             'dismiss' => 'Demitiu', 'training' => 'Pediu a integração de novo para' }.freeze
  INVITE = { 'send' => 'Convidou uma pessoa', 'resend' => 'Reenviou um convite', 'cancel' => 'Cancelou um convite', 'refuse' => 'Recusou um pedido de entrada',
             'approve' => 'Aprovou a entrada de uma pessoa' }.freeze
  SETTINGS = { 'agents' => 'as pessoas', 'inboxes' => 'as caixas de entrada', 'labels' => 'as etiquetas', 'webhooks' => 'as integrações',
               'automation_rules' => 'as automações', 'canned_responses' => 'as respostas prontas', 'macros' => 'as macros',
               'rotta_automatic_labels' => 'as etiquetas automáticas' }.freeze
  STATUS = { 'open' => 'Reabriu a conversa', 'resolved' => 'Finalizou a conversa', 'pending' => 'Deixou a conversa pendente', 'snoozed' => 'Adiou a conversa' }.freeze

  # The same address reads the queue: only these change it.
  FOLLOW_UP = { 'dispatch_now' => 'Enviou o follow-up na hora', 'advance' => 'Pulou uma etapa do follow-up', 'delay' => 'Adiou o follow-up',
                'cancel' => 'Cancelou o follow-up', 'remove_label' => 'Tirou a etiqueta do follow-up', 'config' => 'Mudou a configuração do follow-up',
                'set' => 'Mudou a data da mudança futura' }.freeze

  module_function

  def watched?(membership)
    %i[manager agent].include?(Rotta::Team.role(membership))
  end

  def device(agent)
    text = agent.to_s
    place = text[/iPhone|iPad|Android|Windows|Macintosh|Linux/]
    place = 'Mac' if place == 'Macintosh'
    name = { 'Edge' => /Edg/, 'Opera' => /OPR/, 'Firefox' => /Firefox|FxiOS/, 'Chrome' => /Chrome|CriOS/, 'Safari' => /Safari/ }.find { |_, mark| text.match?(mark) }&.first
    [name, place].compact.join(' no ').presence
  end

  # [kind, text, detail] of a request that went through; nil when it means nothing.
  # labels: the labels of the conversation before it.
  def describe(path, action, input, conversation, labels: [])
    place = path.delete_prefix(BASE)
    name = "#{place}##{action}"
    return labels_changed(conversation, labels) if name == 'conversations/labels#create'
    return SIMPLE[name] if SIMPLE.key?(name)

    case name
    when 'conversations/messages#create' then input['private'].to_s == 'true' ? ['note', 'Escreveu uma nota interna'] : ['message', 'Enviou uma mensagem']
    when 'conversations#toggle_status' then ['customer', STATUS[conversation&.status] || 'Mudou a situação da conversa']
    when 'conversations#ai_pause' then ['customer', input['state'] == 'active' ? 'Ligou a IA' : 'Desligou a IA']
    when 'rotta_follow_up#proxy', 'rotta_follow_up#future'
      act = (input['act'] || input['action']).to_s
      ['customer', FOLLOW_UP[act]] if FOLLOW_UP.key?(act) && (act != 'config' || input['config'].present?)
    when 'rotta_hub#documents' then operation(input)
    when 'rotta_team#member' then member(input)
    when 'rotta_team#invite' then INVITE[input['op']] && ['team', INVITE[input['op']]]
    else settings(place, action)
    end
  end

  def labels_changed(conversation, before)
    now = conversation ? conversation.reload.label_list.to_a : []
    added = now - before
    removed = before - now
    text = [(added.any? ? "Pôs #{added.join(', ')}" : nil), (removed.any? ? "tirou #{removed.join(', ')}" : nil)].compact.join(' e ')
    text.present? ? ['label', text.upcase_first] : nil
  end

  def operation(input)
    return ['document', "Enviou #{DOCUMENTS[input['document_type']] || 'um documento'} para assinatura"] if input['op'] == 'send'

    OPERATIONS[input['op']] && ['freight', OPERATIONS[input['op']]]
  end

  def member(input)
    return unless MEMBER.key?(input['op']) # 'news' is only the master's, who is never written

    who = RottaTeamMember.find_by(user_id: input['user_id'])
    ['team', "#{MEMBER[input['op']]} #{who&.left_details&.dig('name') || who&.user&.name}"]
  end

  def settings(place, action)
    root = place.split('/').first
    return unless SETTINGS.key?(root) && %w[create update destroy].include?(action) && !place.include?('/')

    [action == 'destroy' ? 'warning' : 'settings', "#{{ 'create' => 'Criou', 'update' => 'Mudou', 'destroy' => 'Apagou' }[action]} #{SETTINGS[root]}"]
  end

  def write(account_id, user_id, kind, text, conversation: nil, message_id: nil, device: nil)
    RottaTeamAct.create!(account_id: account_id, user_id: user_id, at: Time.current, kind: kind, detail: { 'text' => text }, device: device, message_id: message_id,
                         conversation_id: conversation&.display_id, customer: conversation&.contact&.name.to_s.first(120).presence)
  end

  # The chat says it is open every 20 seconds; the clock is the server's.
  def here(account_id, user_id)
    now = Time.current
    last = RottaTeamShift.where(user_id: user_id).order(seen_at: :desc).first
    same_day = last && last.started_at.in_time_zone(ZONE).to_date == now.in_time_zone(ZONE).to_date
    return last.update_columns(seen_at: now) if same_day && now - last.seen_at <= GAP # rubocop:disable Rails/SkipsModelValidations

    RottaTeamShift.create!(account_id: account_id, user_id: user_id, started_at: now, seen_at: now)
  end

  def may_read?(viewer, membership)
    return false if membership.nil? || membership.user_id == Rotta::Team::MASTER_ID
    return true if Rotta::Team.master?(viewer)

    Rotta::Team.role(viewer) == :manager && Rotta::Team.role(membership) == :agent
  end

  def day(account, user_id, date)
    zone = ActiveSupport::TimeZone[ZONE]
    day = [(Date.iso8601(date.to_s) rescue zone.today), zone.today].min # rubocop:disable Style/RescueModifier
    span = zone.local(day.year, day.month, day.day).then { |start| start...(start + 1.day) }
    acts = RottaTeamAct.where(account_id: account.id, user_id: user_id, at: span).order(at: :desc).limit(LIMIT).to_a
    shifts = RottaTeamShift.where(account_id: account.id, user_id: user_id, started_at: span).order(:started_at).to_a
    messages = acts.select { |act| act.kind == 'message' }
    { day: day.iso8601, today: day == zone.today, seconds: shifts.sum { |shift| (shift.seen_at - shift.started_at).round },
      shifts: shifts.map { |shift| { from: shift.started_at.iso8601, to: shift.seen_at.iso8601 } },
      count: { messages: messages.size, customers: messages.filter_map(&:conversation_id).uniq.size, documents: acts.count { |act| act.kind == 'document' },
               warnings: acts.count { |act| act.kind == 'warning' } },
      acts: lines(acts) }
  end

  # Messages in a row to the same customer are one line.
  def lines(acts)
    acts.each_with_object([]) do |act, list|
      last = list.last
      if last && act.kind == 'message' && last[:kind] == 'message' && last[:conversation_id] == act.conversation_id && Time.iso8601(last[:from]) - act.at < 900
        last.merge!(times: last[:times] + 1, from: act.at.iso8601)
        next
      end
      list << { id: act.id, kind: act.kind, text: act.detail['text'], at: act.at.iso8601, from: act.at.iso8601, times: 1, conversation_id: act.conversation_id,
                customer: act.customer, device: act.device }
    end
  end

  # Around the requests of who is watched. A failure here never stops the work.
  module Requests
    extend ActiveSupport::Concern

    included do
      before_action :rotta_act_before
      after_action :rotta_act_after
    end

    private

    def rotta_act_membership
      return @rotta_act_membership if defined?(@rotta_act_membership)

      user = current_user
      @rotta_act_membership = user.is_a?(User) && user.id != Rotta::Team::MASTER_ID ? AccountUser.find_by(user_id: user.id, account_id: params[:account_id]) : nil
    end

    def rotta_act_before
      return if request.get? || request.head? || !Rotta::Team::Activity.watched?(rotta_act_membership)

      @rotta_act = { input: params.to_unsafe_h.except('controller', 'action').deep_dup, conversation: rotta_act_conversation }
      @rotta_act[:labels] = @rotta_act[:conversation]&.label_list.to_a if controller_path.end_with?('conversations/labels')
    rescue StandardError => e
      Rails.logger.warn("[RottaTeamActivity] before #{e.class}")
    end

    def rotta_act_after
      return if @rotta_act.nil? || !response.successful?

      kind, text = Rotta::Team::Activity.describe(controller_path, action_name, @rotta_act[:input], @rotta_act[:conversation]&.reload, labels: @rotta_act[:labels].to_a)
      return if kind.nil?

      Rotta::Team::Activity.write(rotta_act_membership.account_id, rotta_act_membership.user_id, kind, text,
                                  conversation: @rotta_act[:conversation], message_id: (@message&.id if %w[message note].include?(kind)),
                                  device: Rotta::Team::Activity.device(request.user_agent))
    rescue StandardError => e
      Rails.logger.warn("[RottaTeamActivity] after #{e.class}")
    end

    def rotta_act_conversation
      own = %w[conversations rotta_calendar rotta_pickups].include?(controller_name)
      number = own ? params[:id] : params[:conversation_id]
      found = number.present? ? Conversation.find_by(account_id: params[:account_id], display_id: number) : nil
      contact = controller_name == 'contacts' ? params[:id] : params[:contact_id]
      found || (contact.present? ? Conversation.where(account_id: params[:account_id], contact_id: contact).order(:id).last : nil)
    end
  end

  module Room
    private

    def update_subscription
      super
      return if @current_account.blank? || !@current_user.is_a?(User) || @current_user.id == Rotta::Team::MASTER_ID
      return unless Rotta::Team::Activity.watched?(AccountUser.find_by(user_id: @current_user.id, account_id: @current_account.id))

      Rotta::Team::Activity.here(@current_account.id, @current_user.id)
    rescue StandardError => e
      Rails.logger.warn("[RottaTeamActivity] here #{e.class}")
    end
  end
end
