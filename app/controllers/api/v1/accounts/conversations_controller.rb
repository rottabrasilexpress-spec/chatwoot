class Api::V1::Accounts::ConversationsController < Api::V1::Accounts::BaseController
  include Events::Types
  include DateRangeHelper
  include HmacConcern
  include ConversationCustomAttributesConcern

  before_action :conversation, except: [:index, :meta, :search, :create, :filter, :ai_status]
  before_action :inbox, :contact, :contact_inbox, only: [:create]

  ATTACHMENT_RESULTS_PER_PAGE = 100

  def index
    result = conversation_finder.perform
    @conversations = result[:conversations].preload(:rotta_pickup)
    @conversations_count = result[:count]
    Rotta::ConversationCards.prepare(@conversations)
  end

  def meta
    result = conversation_finder.perform_meta_only
    @conversations_count = result[:count]
  end

  def search
    result = conversation_finder.perform
    @conversations = result[:conversations]
    @conversations_count = result[:count]
    # Contact lookup powers the regular conversation cards, not the global
    # search snippets. Reuse the bounded, full card serializer (labels/status/
    # sender/latest message) instead of serializing the whole message history.
    if params[:contact_search] == 'true'
      @conversations = @conversations.preload(:rotta_pickup)
      Rotta::ConversationCards.prepare(@conversations)
      render :index
    end
  end

  def ai_status
    conversation_ids = params[:conversation_ids]
    unless conversation_ids.is_a?(Array) && conversation_ids.size.between?(1, RottaAiStatus::Client::MAX_BATCH_SIZE)
      return render json: { error: 'conversation_ids must contain 1 to 100 IDs' }, status: :unprocessable_entity
    end

    ids = conversation_ids.map(&:to_s)
    unless ids.all? { |id| id.match?(/\A\d{1,20}\z/) }
      return render json: { error: 'conversation_ids must be numeric' }, status: :unprocessable_entity
    end

    conversations = Current.account.conversations.includes(:contact_inbox, :inbox, :contact).where(display_id: ids)
    conversations.each { |record| authorize record, :show? }
    remote_jids = conversations.index_with { |record| whatsapp_remote_jid(record) }
    statuses = RottaAiStatus::Client.new.statuses_for(remote_jids.values.compact.uniq)

    render json: {
      statuses: ids.map do |id|
        remote_jid = remote_jids.find { |record, _jid| record.display_id.to_s == id }&.last
        { conversation_id: id, state: remote_jid ? statuses.fetch(remote_jid, 'unknown') : 'unknown',
          toggleable: ai_pause_jid?(remote_jid) }
      end
    }
  end

  # The AI switch of the chat: turns the assistant on ('active') or off
  # ('blocked') for this client, with the same effect as "att, Rotta". One
  # change at a time per conversation; the same request_id never applies twice.
  AI_PAUSE_LOCK_SECONDS = 20

  def ai_pause
    state = params[:state].to_s
    request_id = params[:request_id].to_s
    unless RottaAiStatus::PauseClient::STATES.include?(state) && request_id.match?(/\A[a-f0-9-]{16,64}\z/)
      return render json: { error: 'Pedido inválido' }, status: :unprocessable_entity
    end

    remote_jid = whatsapp_remote_jid(@conversation)
    unless ai_pause_jid?(remote_jid)
      return render json: { error: 'Esta conversa não é de um cliente no WhatsApp' }, status: :unprocessable_entity
    end

    lock_key = "rotta:ai_pause:#{@conversation.id}"
    unless Redis::Alfred.set(lock_key, request_id, nx: true, ex: AI_PAUSE_LOCK_SECONDS)
      return render json: { error: 'A IA desta conversa já está sendo alterada' }, status: :conflict
    end

    begin
      result = RottaAiStatus::PauseClient.new.set(conversation_id: @conversation.display_id, remote_jid: remote_jid,
                                                  state: state, request_id: request_id)
    ensure
      release_ai_pause_lock(lock_key, request_id)
    end

    record_ai_pause_activity(result[:state]) if result[:applied]
    render json: { conversation_id: @conversation.display_id.to_s, state: result[:state] }
  rescue RottaAiStatus::PauseClient::Error => e
    Rails.logger.warn("[RottaAiPause] #{@conversation.display_id}: #{e.message}")
    render json: { error: 'Não foi possível alterar a IA agora. Tente de novo.' }, status: :failed_dependency
  end

  def attachments
    @attachments_count = @conversation.attachments.count
    @attachments = @conversation.attachments
                                .includes({ file_attachment: :blob }, message: [:inbox, { sender: { avatar_attachment: :blob } }])
                                .order(created_at: :desc)
                                .page(attachment_params[:page])
                                .per(ATTACHMENT_RESULTS_PER_PAGE)
  end

  def show; end

  def create
    ActiveRecord::Base.transaction do
      client = @contact_inbox.contact
      # Two requests for the same client at once: the second one waits here.
      client.lock! if Rotta::TwinConversations.whatsapp?(@contact_inbox.inbox)
      @conversation = Rotta::TwinConversations.current(client, @contact_inbox.inbox) ||
                      ConversationBuilder.new(params: params, contact_inbox: @contact_inbox).perform
      Messages::MessageBuilder.new(Current.user, @conversation, params[:message]).perform if params[:message].present?
    end
  end

  def update
    @conversation.update!(permitted_update_params)
  end

  def filter
    result = ::Conversations::FilterService.new(params.permit!, current_user, current_account).perform
    @conversations = result[:conversations].preload(:rotta_pickup)
    if RottaPickup::SORT_KEYS.include?(params[:sort_by])
      closed = @conversations.tagged_with(RottaPickup::CLOSED_LABEL)
      @conversations = RottaPickup.order_conversations(closed, descending: params[:sort_by] == 'pickup_desc')
    end
    @conversations_count = result[:count]
    Rotta::ConversationCards.prepare(@conversations)
  rescue CustomExceptions::CustomFilter::InvalidAttribute,
         CustomExceptions::CustomFilter::InvalidOperator,
         CustomExceptions::CustomFilter::InvalidQueryOperator,
         CustomExceptions::CustomFilter::InvalidValue => e
    render_could_not_create_error(e.message)
  end

  def mute
    @conversation.mute!
    head :ok
  end

  def unmute
    @conversation.unmute!
    head :ok
  end

  def transcript
    render json: { error: 'email param missing' }, status: :unprocessable_entity and return if params[:email].blank?
    return render_payment_required('Email transcript is not available on your plan') unless @conversation.account.email_transcript_enabled?
    return head :too_many_requests unless @conversation.account.within_email_rate_limit?

    ConversationReplyMailer.with(account: @conversation.account).conversation_transcript(@conversation, params[:email])&.deliver_later
    @conversation.account.increment_email_sent_count
    head :ok
  end

  def request_attention
    authorize @conversation, :request_attention?

    Conversations::RequestAttentionService.new(
      conversation: @conversation,
      requester: Current.user
    ).perform
    head :created
  rescue ActiveRecord::RecordNotFound => e
    Rails.logger.warn("Rotta attention request unavailable: #{e.message}")
    head :service_unavailable
  end

  def toggle_status
    # FIXME: move this logic into a service object
    if bot_handoff?
      @conversation.bot_handoff!
    elsif params[:status].present?
      set_conversation_status
      @status = @conversation.save!
    else
      @status = @conversation.toggle_status
    end
    handle_human_open if @conversation.open? && Current.user.is_a?(User)
  end

  def bot_handoff?
    return false unless Current.user.is_a?(AgentBot)

    @conversation.status == 'pending' && params[:status] == 'open'
  end

  def toggle_priority
    @conversation.toggle_priority(params[:priority])
    head :ok
  end

  def toggle_typing_status
    typing_status_manager = ::Conversations::TypingStatusManager.new(@conversation, Current.user, params)
    typing_status_manager.toggle_typing_status
    head :ok
  end

  def update_last_seen
    # Older dashboards call this endpoint automatically for every AI reply.
    # An unmarked call must not clear shared unread state or notifications.
    return head :no_content unless params[:read_source] == 'agent'

    # High-traffic accounts generate excessive DB writes when agents frequently switch between conversations.
    # Throttle last_seen updates to once per hour when there are no unread messages to reduce DB load.
    # Always update immediately if there are unread messages to maintain accurate read/unread state.
    # Visiting a conversation should clear any unread inbox notifications for this conversation.
    Notification::MarkConversationReadService.new(user: Current.user, account: Current.account, conversation: @conversation).perform
    return update_last_seen_on_conversation(DateTime.now.utc, true) if assignee? && @conversation.assignee_unread_messages.any?
    return update_last_seen_on_conversation(DateTime.now.utc, false) if !assignee? && @conversation.unread_messages.any?

    # No unread messages - apply throttling to limit DB writes
    return unless should_update_last_seen?

    update_last_seen_on_conversation(DateTime.now.utc, assignee?)
  end

  def unread
    last_incoming_message = @conversation.messages.incoming.last
    last_seen_at = last_incoming_message.created_at - 1.second if last_incoming_message.present?
    update_last_seen_on_conversation(last_seen_at, true)
  end

  def destroy
    authorize @conversation, :destroy?
    ::Conversations::DeleteService.new(conversation: @conversation, user: Current.user, ip: request.ip).perform
    head :ok
  end

  private

  def whatsapp_remote_jid(conversation)
    RottaAiStatus::RemoteJid.for(conversation)
  end

  # Only a person's WhatsApp chat (not groups or @lid ids) can be paused.
  def ai_pause_jid?(remote_jid)
    remote_jid.to_s.match?(/\A\d{10,15}@s\.whatsapp\.net\z/)
  end

  # The lock expires by itself; a Redis hiccup here must not hide a change
  # n8n already applied.
  def release_ai_pause_lock(lock_key, request_id)
    Redis::Alfred.delete_if_equals(lock_key, request_id)
  rescue StandardError => e
    Rails.logger.warn("[RottaAiPause] lock release failed (#{e.class})")
  end

  def record_ai_pause_activity(state)
    name = Current.user&.available_name.presence || Current.user&.name.presence || 'Atendente'
    content = state == 'blocked' ? "#{name} desligou a IA para este cliente" : "#{name} ligou a IA para este cliente"
    ::Conversations::ActivityMessageJob.perform_later(
      @conversation,
      { account_id: @conversation.account_id, inbox_id: @conversation.inbox_id, message_type: :activity, content: content }
    )
  end

  def permitted_update_params
    # TODO: Move the other conversation attributes to this method and remove specific endpoints for each attribute
    params.permit(:priority)
  end

  def attachment_params
    params.permit(:page)
  end

  def update_last_seen_on_conversation(last_seen_at, update_assignee)
    updates = { agent_last_seen_at: last_seen_at }
    updates[:assignee_last_seen_at] = last_seen_at if update_assignee.present?

    # rubocop:disable Rails/SkipsModelValidations
    @conversation.update_columns(updates)
    # rubocop:enable Rails/SkipsModelValidations

    # Share the agent's read state with the other open dashboards, using the
    # existing read event rather than polling or waiting for another message.
    Rails.configuration.dispatcher.dispatch(CONVERSATION_READ, Time.current, conversation: @conversation)
    ::Conversations::UnreadCounts::Notifier.new(@conversation).perform
    ::Conversations::UnreadCounts::FilteredCountInvalidator.new(Current.account).conversation_changed!
  end

  def should_update_last_seen?
    # Update if at least one relevant timestamp is older than 1 hour or not set
    # This prevents redundant DB writes when agents repeatedly view the same conversation
    agent_needs_update = @conversation.agent_last_seen_at.blank? || @conversation.agent_last_seen_at < 1.hour.ago
    return agent_needs_update unless assignee?

    # For assignees, check both timestamps - update if either is old
    assignee_needs_update = @conversation.assignee_last_seen_at.blank? || @conversation.assignee_last_seen_at < 1.hour.ago
    agent_needs_update || assignee_needs_update
  end

  def set_conversation_status
    @conversation.status = params[:status]
    @conversation.snoozed_until = parse_date_time(params[:snoozed_until].to_s) if params[:snoozed_until]
  end

  def handle_human_open
    @conversation.with_lock do
      @conversation.assignee_agent_bot = nil
      @conversation.assignee = Current.user if Current.user.agent?
      @conversation.save!
    end
  end

  def conversation
    @conversation ||= Rotta::TwinConversations.locate!(Current.account, params[:id])
    authorize @conversation, :show?
  end

  def inbox
    return if params[:inbox_id].blank?

    @inbox = Current.account.inboxes.find(params[:inbox_id])
    authorize @inbox, :show?
  end

  def contact
    return if params[:contact_id].blank?

    @contact = Current.account.contacts.find(params[:contact_id])
  end

  def contact_inbox
    # On WhatsApp the client keeps the conversation they already have.
    @contact_inbox = Rotta::TwinConversations.current(@contact, @inbox)&.contact_inbox || build_contact_inbox

    # fallback for the old case where we do look up only using source id
    # In future we need to change this and make sure we do look up on combination of inbox_id and source_id
    # and deprecate the support of passing only source_id as the param
    lookup_scope = @inbox ? @inbox.contact_inboxes : ContactInbox.joins(:inbox).where(inboxes: { account_id: Current.account.id })
    @contact_inbox ||= lookup_scope.find_by!(source_id: params[:source_id])
    authorize @contact_inbox.inbox, :show?
  rescue ActiveRecord::RecordNotUnique
    render json: { error: 'source_id should be unique' }, status: :unprocessable_entity
  end

  def build_contact_inbox
    return if @inbox.blank? || @contact.blank?

    ContactInboxBuilder.new(
      contact: @contact,
      inbox: @inbox,
      source_id: params[:source_id],
      hmac_verified: hmac_verified?
    ).perform
  end

  def conversation_finder
    @conversation_finder ||= ConversationFinder.new(Current.user, params)
  end

  def assignee?
    @conversation.assignee_id? && Current.user == @conversation.assignee
  end
end

Api::V1::Accounts::ConversationsController.prepend_mod_with('Api::V1::Accounts::ConversationsController')
