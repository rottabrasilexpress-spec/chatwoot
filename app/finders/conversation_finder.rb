class ConversationFinder
  attr_reader :current_user, :current_account, :params

  DEFAULT_STATUS = 'open'.freeze
  SORT_OPTIONS = {
    'last_activity_at_asc' => %w[sort_on_last_activity_at asc],
    'last_activity_at_desc' => %w[sort_on_last_activity_at desc],
    'created_at_asc' => %w[sort_on_created_at asc],
    'created_at_desc' => %w[sort_on_created_at desc],
    'priority_asc' => %w[sort_on_priority asc],
    'priority_desc' => %w[sort_on_priority desc],
    'waiting_since_asc' => %w[sort_on_waiting_since asc],
    'waiting_since_desc' => %w[sort_on_waiting_since desc],
    'priority_desc_created_at_asc' => %w[sort_on_priority_created_at desc],
    'unread' => %w[sort_on_unread desc],

    # To be removed in v3.5.0
    'latest' => %w[sort_on_last_activity_at desc],
    'sort_on_created_at' => %w[sort_on_created_at asc],
    'sort_on_priority' => %w[sort_on_priority desc],
    'sort_on_waiting_since' => %w[sort_on_waiting_since asc]
  }.with_indifferent_access
  # assumptions
  # inbox_id if not given, take from all conversations, else specific to inbox
  # assignee_type if not given, take 'all'
  # conversation_status if not given, take 'open'

  # response of this class will be of type
  # {conversations: [array of conversations], count: {open: count, resolved: count}}

  # params
  # assignee_type, inbox_id, :status

  def initialize(current_user, params)
    @current_user = current_user
    @current_account = current_user.account
    @is_admin = current_account.account_users.find_by(user_id: current_user.id)&.administrator?
    @params = params
  end

  def perform
    set_up

    mine_count, unassigned_count, all_count = set_count_for_all_conversations
    assigned_count = all_count - unassigned_count

    filter_by_assignee_type

    {
      conversations: conversations,
      count: {
        mine_count: mine_count,
        assigned_count: assigned_count,
        unassigned_count: unassigned_count,
        all_count: all_count
      }
    }
  end

  def perform_meta_only
    set_up

    mine_count, unassigned_count, all_count, = set_count_for_all_conversations
    assigned_count = all_count - unassigned_count

    {
      count: {
        mine_count: mine_count,
        assigned_count: assigned_count,
        unassigned_count: unassigned_count,
        all_count: all_count
      }
    }
  end

  private

  def set_up
    set_inboxes
    set_team
    set_assignee_type

    find_all_conversations
    filter_by_status if !params[:q] || params[:status].present?
    filter_by_team
    filter_by_labels
    filter_by_query
    filter_by_source_id
  end

  def set_inboxes
    @inbox_ids = if params[:inbox_id]
                   @current_user.assigned_inboxes.where(id: params[:inbox_id])
                 else
                   @current_user.assigned_inboxes.pluck(:id)
                 end
  end

  def set_assignee_type
    @assignee_type = params[:assignee_type]
  end

  def set_team
    @team = current_account.teams.find(params[:team_id]) if params[:team_id]
  end

  def find_conversation_by_inbox
    @conversations = current_account.conversations

    # Rotta: without an inbox, the lists are WhatsApp only; e-mails are read in
    # the Gmail tab, which always asks for its e-mail inbox.
    unless params[:inbox_id]
      email_inboxes = current_account.inboxes.where(channel_type: 'Channel::Email').select(:id)
      @conversations = @conversations.where.not(inbox_id: email_inboxes)
      return
    end

    @conversations = @conversations.where(inbox_id: @inbox_ids)
  end

  def find_all_conversations
    find_conversation_by_inbox
    # Apply permission-based filtering
    @conversations = Conversations::PermissionFilterService.new(
      @conversations,
      current_user,
      current_account
    ).perform
    filter_by_conversation_type if params[:conversation_type]
    @conversations
  end

  def filter_by_assignee_type
    case @assignee_type
    when 'me'
      @conversations = @conversations.assigned_to(current_user)
    when 'unassigned'
      @conversations = @conversations.unassigned
    when 'assigned'
      @conversations = @conversations.assigned
    end
    @conversations
  end

  def filter_by_conversation_type
    case @params[:conversation_type]
    when 'mention'
      conversation_ids = current_account.mentions.where(user: current_user).pluck(:conversation_id)
      @conversations = @conversations.where(id: conversation_ids)
    when 'participating'
      participant_conversation_ids = ConversationParticipant.where(account_id: current_account.id, user_id: current_user.id).select(:conversation_id)
      @conversations = @conversations.where(id: participant_conversation_ids)
    when 'unattended'
      @conversations = @conversations.unattended
    when 'awaiting_reply'
      @conversations = @conversations.awaiting_reply
    when 'unread'
      @conversations = @conversations
                                   .joins(:messages)
                                   .where(messages: {
                                            account_id: current_account.id,
                                            message_type: Message.message_types[:incoming]
                                          })
                                   .where(unread_since_last_seen_condition)
                                   .where.not(status: Conversation.statuses[:resolved])
                                   .distinct
    when 'priority'
      @conversations = @conversations.prioritized
    when 'archived'
      @conversations = @conversations.resolved
    end
    @conversations
  end

  def filter_by_query
    return unless params[:q]

    if params[:contact_search] == 'true'
      @conversations = Conversations::ContactSearchService.new(@conversations, params[:q]).perform
      return
    end

    allowed_message_types = [Message.message_types[:incoming], Message.message_types[:outgoing]]
    query = 'messages.content ILIKE :search OR contacts.name ILIKE :search OR contacts.phone_number ILIKE :search'
    query_parameters = { search: "%#{params[:q]}%" }
    phone_query = params[:q].to_s.gsub(/\D/, '')
    if phone_query.length >= 4
      query << " OR regexp_replace(COALESCE(contacts.phone_number, ''), '[^0-9]', '', 'g') LIKE :phone_search"
      query << " OR regexp_replace(COALESCE(contact_inboxes.source_id, ''), '[^0-9]', '', 'g') LIKE :phone_search"
      query_parameters[:phone_search] = "%#{phone_query}%"
    end

    matching_ids = @conversations.joins(:messages).left_joins(:contact)
                                  .left_joins(:contact_inbox)
                                  .where(
                                    "(#{query})",
                                    query_parameters
                                  )
                                  .where(messages: { message_type: allowed_message_types })
                                  .select('conversations.id')
    @conversations = @conversations.where(id: matching_ids)
  end

  def filter_by_status
    if params[:status] == 'all'
      # The main "Todos" view is the active workspace. Resolved conversations
      # belong exclusively to Arquivados, except when a label view is being
      # requested: labels are also used as workflow buckets such as
      # FINALIZADOS, so those views must include resolved conversations.
      return if params[:labels].present?
      return if params[:conversation_type] == 'archived'

      @conversations = @conversations.where.not(status: Conversation.statuses[:resolved])
      return
    end

    @conversations = @conversations.where(status: params[:status] || DEFAULT_STATUS)
  end

  def filter_by_team
    return unless @team

    @conversations = @conversations.where(team: @team)
  end

  def filter_by_labels
    return unless params[:labels]

    @conversations = @conversations.tagged_with(params[:labels], any: true)
  end

  def filter_by_source_id
    return unless params[:source_id]

    @conversations = @conversations.joins(:contact_inbox)
    @conversations = @conversations.where(contact_inboxes: { source_id: params[:source_id] })
  end

  def unread_since_last_seen_condition
    messages = Message.arel_table
    conversations = Conversation.arel_table

    conversations[:agent_last_seen_at].eq(nil).or(messages[:created_at].gt(conversations[:agent_last_seen_at]))
  end

  def set_count_for_all_conversations
    return legacy_count_for_all_conversations if @conversations.limit_value || @conversations.offset_value || @conversations.eager_loading?

    counts = @conversations.unscope(:order).pick(
      Arel.sql("COUNT(*) FILTER (WHERE assignee_id = #{current_user.id})"),
      Arel.sql('COUNT(*) FILTER (WHERE assignee_id IS NULL AND assignee_agent_bot_id IS NULL)'),
      Arel.sql('COUNT(*)')
    )
    counts || [0, 0, 0]
  end

  def legacy_count_for_all_conversations
    [
      @conversations.assigned_to(current_user).count,
      @conversations.unassigned.count,
      @conversations.count
    ]
  end

  def current_page
    params[:page] || 1
  end

  def conversations_base_query
    @conversations.includes(
      { taggings: :tag }, :inbox, { assignee: { avatar_attachment: [:blob] } }, { contact: { avatar_attachment: [:blob] } }, :team, :contact_inbox
    )
  end

  def conversations
    @conversations = sort_conversations(conversations_base_query)
    if params[:updated_within].present?
      @conversations.where('conversations.updated_at > ?', Time.zone.now - params[:updated_within].to_i.seconds)
    else
      requested_per_page = params[:per_page].to_i
      default_per_page = ENV.fetch('CONVERSATION_RESULTS_PER_PAGE', '25').to_i
      per_page = requested_per_page.positive? ? [requested_per_page, 100].min : default_per_page

      @conversations.page(current_page).per(per_page)
    end
  end

  def sort_conversations(scope)
    if Array(params[:labels]) == [RottaPickup::CLOSED_LABEL] && params[:q].blank?
      return RottaPickup.order_conversations(scope, descending: params[:sort_by] == 'pickup_desc')
    end

    # Pin priority must be applied before pagination, not only to loaded cards.
    # Keep the existing permission, status, label and archive filters unchanged.
    scope = scope.order(Arel.sql(
      "CASE WHEN conversations.custom_attributes ->> 'rotta_pinned' IN ('true', '1') THEN 0 ELSE 1 END ASC"
    ))

    sort_by, sort_order = SORT_OPTIONS[params[:sort_by]] || SORT_OPTIONS['last_activity_at_desc']
    scope.public_send(sort_by, sort_order)
  end
end
ConversationFinder.prepend_mod_with('ConversationFinder')
