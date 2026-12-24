class Api::V1::Accounts::Captain::ConversationAiController < Api::V1::Accounts::BaseController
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
    render json: { ok: false, error: 'A leitura da conversa demorou mais que o limite seguro.' }, status: :failed_dependency
  rescue ActiveRecord::RecordNotFound
    render json: { ok: false, error: 'Conversa não encontrada.' }, status: :not_found
  rescue ArgumentError => e
    render json: { ok: false, error: e.message }, status: :unprocessable_entity
  rescue StandardError => e
    Rails.logger.error("[ConversationAi::Profile] error=#{e.class}")
    render json: { ok: false, error: 'Não foi possível preencher o perfil agora.' }, status: :failed_dependency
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

  private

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
end
