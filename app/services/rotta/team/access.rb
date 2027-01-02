# What a "Atendente" reaches. The list is closed: whatever is not here is denied,
# including anything a new version of the chat brings. The master and the manager
# never go through it.
module Rotta::Team::Access
  BASE = 'api/v1/accounts/'.freeze

  # key => [group, on by default, name, what it does]
  PERMISSIONS = {
    'reply' => ['Atendimento', true, 'Responder clientes', 'Enviar mensagens, áudios e arquivos'],
    'start' => ['Atendimento', true, 'Começar conversas novas', 'Chamar um número que ainda não falou com a empresa'],
    'finish' => ['Atendimento', true, 'Finalizar conversas', 'Finalizar e reabrir uma conversa'],
    'labels' => ['Atendimento', true, 'Mudar etiquetas', 'Mover o cliente de etapa'],
    'ai' => ['Atendimento', true, 'Ligar e desligar a IA', 'O botão da IA em cada conversa'],
    'client' => ['Atendimento', true, 'Corrigir dados do cliente', 'Nome, telefone e perfil da mudança'],
    'delete' => ['Atendimento', false, 'Apagar mensagens', 'Apagar uma mensagem da conversa'],
    'freight' => ['Fretes e documentos', true, 'Criar e mudar fretes', 'Valor do cliente, datas, endereços e itens'],
    'contract' => ['Fretes e documentos', true, 'Enviar contrato', 'Enviar, lembrar e cancelar a assinatura'],
    'service_order' => ['Fretes e documentos', true, 'Enviar ordem de serviço', 'Enviar, lembrar e cancelar a assinatura'],
    'inventory' => ['Fretes e documentos', true, 'Enviar inventário', 'Enviar, lembrar e cancelar a assinatura'],
    'group' => ['Fretes e documentos', true, 'Criar grupo no WhatsApp', 'O grupo do frete com o motorista'],
    'calendar' => ['Fretes e documentos', true, 'Calendário', 'Mudar as datas marcadas'],
    'drivers' => ['Fretes e documentos', true, 'Motoristas', 'Ler documentos e ligar o motorista ao frete'],
    'cancel_freight' => ['Fretes e documentos', false, 'Cancelar fretes', 'Marcar que o cliente desistiu'],
    'payments' => ['Dinheiro', false, 'Pagamentos do cliente', 'Ver e marcar sinal, coleta e entrega'],
    'driver_value' => ['Dinheiro', false, 'Valor do motorista', 'Ver e preencher o valor pago ao motorista']
  }.freeze

  # controller => actions
  OPEN = {
    'api/v1/accounts' => %w[show update_active_at cache_keys],
    'api/v1/profiles' => %w[show update availability auto_offline set_active_account],
    'api/v1/notification_subscriptions' => %w[create destroy],
    "#{BASE}agents" => %w[index], "#{BASE}assignable_agents" => %w[index],
    "#{BASE}inboxes" => %w[index show assignable_agents agent_bot message_templates],
    "#{BASE}labels" => %w[index show], "#{BASE}teams" => %w[index show], "#{BASE}canned_responses" => %w[index],
    "#{BASE}custom_attribute_definitions" => %w[index show], "#{BASE}custom_filters" => %w[index show],
    "#{BASE}macros" => %w[index], "#{BASE}dashboard_apps" => %w[index], "#{BASE}integrations/apps" => %w[index],
    "#{BASE}search" => %w[index conversations messages contacts], "#{BASE}upload" => %w[create],
    "#{BASE}notifications" => %w[index update destroy read_all unread_count destroy_all snooze unread],
    "#{BASE}notification_settings" => %w[show update],
    "#{BASE}contacts" => %w[index show update create active search filter contactable_inboxes],
    "#{BASE}contacts/conversations" => %w[index], "#{BASE}contacts/labels" => %w[index], "#{BASE}contacts/attachments" => %w[index],
    "#{BASE}contacts/notes" => %w[index show create], "#{BASE}contacts/contact_inboxes" => %w[create],
    "#{BASE}conversation_followings" => %w[index show update destroy],
    "#{BASE}conversations" => %w[index create show meta search filter ai_status mute unmute toggle_status toggle_priority ai_pause
                                 toggle_typing_status update_last_seen unread attachments inbox_assistant],
    "#{BASE}conversations/unread_counts" => %w[index], "#{BASE}conversations/labels" => %w[index create],
    "#{BASE}conversations/messages" => %w[index create destroy translate retry edit react pin forward star],
    "#{BASE}conversations/assignments" => %w[create], "#{BASE}conversations/participants" => %w[show create],
    "#{BASE}conversations/draft_messages" => %w[show update destroy], "#{BASE}conversations/direct_uploads" => %w[create],
    "#{BASE}conversations/audio_transcriptions" => %w[create],
    "#{BASE}captain/tasks" => %w[rewrite summarize reply_suggestion follow_up],
    "#{BASE}captain/conversation_ai" => %w[profile automatic_brief],
    "#{BASE}rotta_pickups" => %w[index show update reminders acknowledge],
    "#{BASE}rotta_calendar" => %w[index show alerts later crew done finish dates undo answer read reading],
    "#{BASE}rotta_linked_quotes" => %w[index search link undo],
    "#{BASE}rotta_automatic_labels" => %w[show person_needed],
    "#{BASE}rotta_team" => %w[me], "#{BASE}rotta_training" => %w[show update], "#{BASE}rotta_announcements" => %w[pending read],
    "#{BASE}rotta_reports" => %w[index create unseen seen upload], "#{BASE}rotta_push" => %w[test],
    "#{BASE}rotta_hub" => %w[refresh remind reminder resend_document cancel_document outside_papers outside_signature download_document
                             documents contract_drafts contract_preview contract_check driver_documents driver_document inventory_drafts
                             freight_driver unlink_freight_driver driver_whatsapp driver_photo contact_photo payments update_payment
                             payment_text payment_scan payments_overview payment_job group_welcome link_preview link_preview_image route
                             route_insights antt_status quote_cubage recalculate_cubage quote_history divergence_check
                             divergence_override closing_gaps]
  }.transform_values { |actions| actions.to_set.freeze }.freeze

  NEEDS = {
    'conversations/messages' => { 'create' => 'reply', 'retry' => 'reply', 'edit' => 'reply', 'react' => 'reply', 'pin' => 'reply',
                                  'forward' => 'reply', 'destroy' => 'delete' },
    'conversations/direct_uploads' => { 'create' => 'reply' },
    'contacts' => { 'create' => 'start', 'update' => 'client' },
    'contacts/contact_inboxes' => { 'create' => 'start' },
    'conversations' => { 'create' => 'start', 'toggle_status' => 'finish', 'ai_pause' => 'ai' },
    'conversations/assignments' => { 'create' => 'finish' },
    'conversations/labels' => { 'create' => 'labels' },
    'rotta_pickups' => { 'update' => 'calendar' },
    'rotta_linked_quotes' => { 'link' => 'client', 'undo' => 'client' },
    'rotta_calendar' => { 'crew' => 'calendar', 'done' => 'calendar', 'finish' => 'labels', 'dates' => 'calendar', 'undo' => 'calendar',
                          'answer' => 'calendar', 'read' => 'calendar' },
    'rotta_hub' => { 'outside_signature' => 'contract', 'contract_drafts' => 'contract', 'contract_preview' => 'contract',
                     'driver_documents' => 'drivers', 'inventory_drafts' => 'inventory', 'unlink_freight_driver' => 'drivers',
                     'payments' => 'payments', 'update_payment' => 'payments', 'payment_text' => 'payments', 'payment_scan' => 'payments',
                     'payments_overview' => 'payments', 'group_welcome' => 'group', 'recalculate_cubage' => 'client' }
  }.transform_keys { |name| "#{BASE}#{name}" }.freeze

  # The window of the documents is one address with many operations.
  OPERATIONS = {
    'review' => nil, 'progress' => nil, 'files' => nil, 'move_info' => nil, 'paper' => nil, 'paper_done' => nil, 'find_paper' => nil,
    'read_file' => nil, 'verify' => nil, 'preview' => nil, 'copy_emails' => 'freight', 'draft' => 'freight', 'contract' => 'freight',
    'read' => 'freight', 'save' => 'freight', 'driver' => 'drivers', 'new_move' => 'freight', 'undo_move' => 'freight', 'send' => :document,
    'clear' => 'freight', 'cancel_info' => 'cancel_freight', 'cancel_move' => 'cancel_freight', 'reactivate_move' => 'cancel_freight',
    'refund_move' => 'payments'
  }.freeze
  DOCUMENTS = %w[contract service_order inventory].freeze
  # The look of the chat and the notices are theirs. Name, e-mail and password are not.
  OWN_PROFILE = %w[ui_settings account_id].freeze

  DENIED = 'Esta função é só da chefia.'.freeze
  OFF = 'Esta função não está liberada para você. Fale com a equipe.'.freeze
  ORDER = 'A ordem de serviço tem o valor do motorista. Você pode enviar, mas não abrir.'.freeze

  module_function

  def allowed(changes)
    PERMISSIONS.to_h { |key, rule| [key, changes.to_h.key?(key) ? changes[key] == true : rule[1]] }
  end

  # nil when the request may go on; otherwise why not.
  # doc: what an envelope_id in the request is, found by the caller.
  def refusal(can, controller, action, params, doc: nil)
    return DENIED unless OPEN[controller]&.include?(action)
    return OFF if (need = NEEDS.dig(controller, action)) && !can[need]

    case controller
    when 'api/v1/profiles' then own_profile(action, params)
    when "#{BASE}contacts" then driver_money(can, params) if %w[create update].include?(action)
    when "#{BASE}rotta_hub" then freight(can, action, params, doc)
    end
  end

  def own_profile(action, params)
    return unless action == 'update'

    fields = params['profile']
    DENIED unless fields.respond_to?(:keys) && (fields.keys.map(&:to_s) - OWN_PROFILE).empty?
  end

  def freight(can, action, params, doc)
    case action
    when 'documents' then operation(can, params)
    when 'remind', 'resend_document', 'cancel_document' then OFF unless can[doc]
    when 'download_document' then order_hidden(can, doc)
    when 'inventory_drafts' then driver_money(can, params)
    end
  end

  def operation(can, params)
    name = params['op'].to_s
    return DENIED unless OPERATIONS.key?(name)

    type = params['document_type'].to_s
    need = OPERATIONS[name]
    need = DOCUMENTS.include?(type) ? type : 'nobody' if need == :document
    return OFF if need && !can[need]
    # Redoing what the client already signed is a decision of the lead.
    return DENIED if name == 'clear' && params['accept_signed'] == true

    (order_hidden(can, type) if name == 'preview') || driver_money(can, params)
  end

  def order_hidden(can, type)
    ORDER if type == 'service_order' && !can['driver_value']
  end

  # Typing the driver's value needs the permission, wherever it is typed.
  def driver_money(can, params)
    OFF if !can['driver_value'] && Rotta::Team::Redaction.mentions?(params, Rotta::Team::Redaction::DRIVER)
  end
end
