class Api::V1::Accounts::RottaAutomaticLabelsController < Api::V1::Accounts::BaseController
  before_action :ensure_agent

  def show
    render json: payload
  end

  def update
    Rotta::AutomaticLabels::Settings.update(Current.account, params.require(:settings).permit(*Rotta::AutomaticLabels::Settings::KEYS))
    render json: payload
  end

  # The buttons of "Precisa de uma pessoa" in the conversation.
  def person_needed
    conversation = Current.account.conversations.find_by!(display_id: params[:conversation_id])
    authorize conversation, :show?
    person = Rotta::PersonNeeded.new(conversation)
    done = case params[:decision]
           when 'resolved' then person.resolve!(current_user)
           when 'reopen' then person.reopen!
           when 'not_yet' then person.not_yet!(params[:message_id])
           end
    return render json: { error: 'Este cliente já saiu do aviso.' }, status: :unprocessable_entity unless done

    render json: { info: person.info }
  end

  private

  def ensure_agent
    return if Current.account_user&.agent? || Current.account_user&.administrator?

    raise Pundit::NotAuthorizedError
  end

  def payload
    logs = Current.account.rotta_automatic_label_logs.order(created_at: :desc).limit(40)
    {
      settings: Rotta::AutomaticLabels::Settings.for(Current.account),
      logs: logs.map do |log|
        {
          id: log.id, automation_key: log.automation_key, status: log.status,
          error_message: log.error_message, conversation_id: log.conversation_id,
          metadata: log.metadata, created_at: log.created_at
        }
      end
    }
  end
end
