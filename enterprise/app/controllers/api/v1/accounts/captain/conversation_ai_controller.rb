class Api::V1::Accounts::Captain::ConversationAiController < Api::V1::Accounts::BaseController
  ALLOWED_ACTIONS = %w[add_label remove_label send_public_message create_private_note set_status update_contact_name].freeze
  ALLOWED_STATUSES = %w[open pending resolved].freeze

  def automatic_brief
    return head :not_found unless ConversationAiBrief.enabled_for?(Current.account.id)
    return head :not_found unless Current.user.is_a?(User) && Current.user.id == ConversationAiBrief.recipient_id

    conversation = Current.account.conversations.find_by!(display_id: params[:conversation_id])
    authorize conversation, :show?

    brief = ConversationAiBrief.find_by(conversation: conversation, user: Current.user)
    response.headers['Cache-Control'] = 'no-store'
    unless brief&.available?
      ConversationAi::AutomaticBriefJob.recover_caio(conversation, brief)
      return head :no_content
    end

    render json: { state: brief.state, result: brief.result, version: brief.triggered_at.iso8601(6) }
  end

  def actions
    conversation = Current.account.conversations.find_by!(display_id: params[:conversation_id])
    authorize conversation, :show?

    # Rails reserves params[:action] for the controller method name (`actions`).
    # Read the JSON body directly so the n8n contract can safely keep using
    # `action: "..."` without being overwritten by the route metadata.
    action = request.request_parameters['action'].presence || request.request_parameters[:action].presence || permitted_params[:operation].to_s
    unless ALLOWED_ACTIONS.include?(action)
      return render json: { ok: false, error: 'Ação não permitida.' }, status: :unprocessable_entity
    end

    Rails.logger.info(
      "[ConversationAi::Action] account_id=#{Current.account.id} conversation_id=#{conversation.display_id} " \
      "user_id=#{Current.user.id} action=#{action}"
    )

    before_state = conversation_state(conversation)
    result = Current.account.transaction do
      action_result = case action
                      when 'add_label'
                        update_labels(conversation, add: permitted_params[:label])
                      when 'remove_label'
                        update_labels(conversation, remove: permitted_params[:label])
                      when 'send_public_message'
                        create_message(conversation, content: permitted_params[:content], private: false)
                      when 'create_private_note'
                        create_message(conversation, content: permitted_params[:content], private: true)
                      when 'set_status'
                        update_status(conversation, permitted_params[:status])
                      when 'update_contact_name'
                        update_contact_name(conversation, permitted_params[:name])
                      end

      record_action_audit!(
        conversation: conversation,
        action: action,
        before_state: before_state,
        result: action_result
      )
      action_result
    end

    render json: { ok: true, action: action, conversation_id: conversation.display_id, result: result }
  rescue ActiveRecord::RecordNotFound
    render json: { ok: false, error: 'Conversa não encontrada.' }, status: :not_found
  rescue ArgumentError => e
    render json: { ok: false, error: e.message }, status: :unprocessable_entity
  end

  def profile
    conversation = Current.account.conversations.find_by!(display_id: params[:conversation_id])
    authorize conversation, :show?

    result = ConversationAi::ProfileService.new(
      conversation: conversation,
      user: Current.user,
      route_only: ActiveModel::Type::Boolean.new.cast(params[:route_only])
    ).call

    render json: result
  rescue GlobalAiAssistant::OpenRouterClient::TimeoutError
    render json: { ok: false, error: 'A leitura da conversa demorou mais que o limite seguro.' }, status: :gateway_timeout
  rescue ActiveRecord::RecordNotFound
    render json: { ok: false, error: 'Conversa não encontrada.' }, status: :not_found
  rescue ArgumentError => e
    render json: { ok: false, error: e.message }, status: :unprocessable_entity
  rescue StandardError => e
    Rails.logger.error("[ConversationAi::Profile] error=#{e.class}")
    render json: { ok: false, error: 'Não foi possível preencher o perfil agora.' }, status: :bad_gateway
  end

  # The agent's decision about a card: approve, reject or undo.
  def decide
    message = own_answer
    text = params[:text].presence
    message = GlobalAiAssistant::Copilot::Decision.new(message: message, user: Current.user)
                                                  .call(action_id: params.require(:action_id).to_s, decision: params.require(:decision).to_s, text: text)
    render json: message.push_event_data
  rescue ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # Thumbs up or down, and which text went to the message field.
  def feedback
    message = own_answer
    message.with_lock do
      data = message.message.deep_dup
      data['rating'] = params[:rating].presence_in(%w[up down]) if params.key?(:rating)
      text = Array(data['texts']).find { |item| item['id'] == params[:text_id] }
      text['used_at'] = Time.current.to_i if text
      message.update!(message: data.compact)
      Rotta::CopilotLearnJob.set(wait: Rotta::CopilotLearnJob::SENT_WITHIN).perform_later(message.id, text['id']) if text
    end
    render json: message.push_event_data
  end

  def memories
    memory = copilot_memory
    render json: { items: memory.all.map(&:card), length: memory.length,
                   defaults: GlobalAiAssistant::Copilot::Templates::DEFAULTS.map { |title, body| { title: title, body: body } } }
  end

  def save_memory
    if params.key?(:length)
      length = params[:length].presence_in(GlobalAiAssistant::Copilot::Prompt::LENGTHS.keys)
      return render json: { error: 'Tamanho inválido.' }, status: :unprocessable_entity unless length

      copilot_memory.set_preference('tamanho', length)
    else
      lesson = GlobalAiAssistant::Copilot::Memory.check(kind: params[:kind], title: params[:title], body: params[:body], replaces: params[:id])
      copilot_memory.save!(lesson, origin: 'agente')
    end
    memories
  rescue ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  def forget_memory
    RottaAiMemory.where(account: Current.account).where.not(kind: 'preferencia').find(params[:id]).update!(active: false)
    memories
  end

  REHEARSAL_MODELS = %w[deepseek/deepseek-v4.1-flash-1214 anthropic/claude-haiku-5.5 anthropic/claude-sonnet-5.6].freeze

  # Administrators try a question without saving anything.
  def rehearsal
    return head :forbidden unless Current.account_user&.administrator?
    return render json: JSON.parse(Redis::Alfred.get(rehearsal_key(params[:id])) || '{"pending":true}') if request.get?

    conversation = Current.account.conversations.find_by!(display_id: params[:conversation_id])
    authorize conversation, :show?
    model = params[:model].presence_in(REHEARSAL_MODELS) || REHEARSAL_MODELS.first
    engine = { models: [model], reasoning: { effort: params[:effort].presence_in(%w[low medium high]) || 'low' }, max_tokens: 16_000 }
    id = SecureRandom.uuid
    history = Array(params[:history]).first(6).map { |entry| entry.permit(:role, :content).to_h }
    Rotta::CopilotRehearsalJob.perform_later(rehearsal_key(id), conversation.id, Current.user.id, params.require(:question).to_s.first(6_000), engine, history)
    render json: { id: id }
  end

  private

  def rehearsal_key(id)
    "rotta:copilot_rehearsal:#{Current.user.id}:#{id}"
  end

  def copilot_memory
    GlobalAiAssistant::Copilot::Memory.new(account: Current.account, user: Current.user)
  end

  # Only the person who asked decides about the answer, and only while they
  # can still see the conversation.
  def own_answer
    message = CopilotMessage.assistant.joins(:copilot_thread)
                            .where(copilot_threads: { account_id: Current.account.id, user_id: Current.user.id }).find(params.require(:message_id))
    conversation = message.copilot_thread.private_conversation
    raise ActiveRecord::RecordNotFound if conversation.nil?

    authorize conversation, :show?
    message
  end

  def update_labels(conversation, add: nil, remove: nil)
    labels = conversation.label_list
    normalized = (add || remove).to_s.strip
    raise ArgumentError, 'Etiqueta é obrigatória.' if normalized.blank?

    if add
      label_title = account_label_title(normalized)
      raise ArgumentError, 'Etiqueta não encontrada.' if label_title.blank?

      labels = (labels + [label_title]).uniq
    else
      requested_label_key = label_key(normalized)
      labels = labels.reject { |label| label_key(label) == requested_label_key }
    end

    conversation.update_labels(labels)
    { labels: conversation.label_list }
  end

  def account_label_title(value)
    requested_label_key = label_key(value)
    Current.account.labels.find do |label|
      label_key(label.title) == requested_label_key
    end&.title
  end

  def label_key(value)
    I18n.transliterate(value.to_s).downcase.gsub(/[^a-z0-9]/, '')
  end

  def create_message(conversation, content:, private:)
    raise ArgumentError, 'Texto é obrigatório.' if content.to_s.strip.blank?

    message = Messages::MessageBuilder.new(
      Current.user,
      conversation,
      ActionController::Parameters.new(content: content, private: private)
    ).perform
    { message_id: message.id, private: message.private? }
  end

  def update_status(conversation, status)
    raise ArgumentError, 'Status inválido.' unless ALLOWED_STATUSES.include?(status.to_s)

    conversation.update!(status: status)
    { status: conversation.status }
  end

  def update_contact_name(conversation, name)
    normalized_name = name.to_s.strip
    raise ArgumentError, 'Nome do contato é obrigatório.' if normalized_name.blank?
    raise ArgumentError, 'Nome do contato é muito longo.' if normalized_name.length > 120

    conversation.contact.update!(name: normalized_name)
    { contact_id: conversation.contact.id, contact_name: conversation.contact.name }
  end

  def conversation_state(conversation)
    {
      labels: conversation.label_list,
      status: conversation.status,
      contact_name: conversation.contact&.name
    }
  end

  def record_action_audit!(conversation:, action:, before_state:, result:)
    Enterprise::AuditLog.create!(
      action: 'conversation_ai_action',
      auditable: conversation,
      associated: Current.account,
      user: Current.user,
      username: Current.user&.email,
      request_uuid: request.request_id,
      remote_address: request.remote_ip,
      audited_changes: {
        source: 'conversation_ai',
        action: action,
        conversation_display_id: conversation.display_id,
        before: before_state,
        after: conversation_state(conversation),
        result: result
      }.deep_stringify_keys
    )
  end

  def permitted_params
    params.permit(:conversation_id, :label, :content, :status, :operation, :name)
  end
end
