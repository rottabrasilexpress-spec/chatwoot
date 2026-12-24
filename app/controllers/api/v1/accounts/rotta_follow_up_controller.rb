class Api::V1::Accounts::RottaFollowUpController < Api::V1::Accounts::BaseController
  ALLOWED_ACTIONS = %w[list config dispatch_now advance delay cancel remove_label].freeze
  MUTATING_ACTIONS = %w[dispatch_now advance delay cancel].freeze
  MUTABLE_REMOTE_STATUSES = %w[pending queued processing syncing sync_failed failed_send failed_labels].freeze
  FOLLOW_UP_STAGE_KEYS = %w[
    contato-instantaneo primeiro-contato segundo-contato terceiro-contato ultimo-contato
    orcamento-instantaneo orcamento-feito orcamento-tentativa-2 orcamento-tentativa-3
    orcamento-tentativa-4 orcamento-5-dias orcamento-10-dias orcamento-15-dias
  ].freeze
  HISTORICAL_REMOTE_STATUSES = %w[history_only sent_history].freeze
  RECOVERY_ACTIVE_STATUSES = %w[pending queued processing syncing sync_failed sending failed_send failed_labels].freeze
  INSTANT_STAGE_KEYS = %w[contato-instantaneo orcamento-instantaneo].freeze
  RECONCILABLE_STAGE_KEYS = (FOLLOW_UP_STAGE_KEYS - INSTANT_STAGE_KEYS).freeze
  MAX_RECONCILIATION_BATCH = 50

  def proxy
    submitted_payload = JSON.parse(request.raw_post.presence || '{}')
    payload = submitted_payload.slice(
      'action', 'job_id', 'hours', 'conversation_id', 'label', 'config'
    )
    action = payload['action'].to_s

    if action == 'list' && submitted_payload.key?('conversation_id')
      return conversation_list(submitted_payload)
    end
    if action == 'list' && submitted_payload.key?('page')
      return paginated_list(submitted_payload)
    end
    return legacy_list if action == 'list'
    return render json: RottaFollowUp::Alerts.cached(Current.account.id) if action == 'alerts'

    unless ALLOWED_ACTIONS.include?(action)
      return render json: { ok: false, error: 'Ação de follow-up inválida.' }, status: :unprocessable_entity
    end

    payload['account_id'] = Current.account.id

    if action == 'remove_label'
      return remove_label(payload)
    end

    if MUTATING_ACTIONS.include?(action)
      return unless authorize_remote_job(payload)
    end

    response = RottaFollowUp::AdminClient.request(
      payload.slice('action', 'job_id', 'hours', 'conversation_id', 'account_id', 'config')
    )
    invalidate_list_snapshots if action != 'list' && response.success?
    body = response.body
    body = scope_list_body(body) if action == 'list' && body.is_a?(Hash)
    body = reconcile_missing_follow_up_jobs(body) if action == 'list' && body.is_a?(Hash)
    body = add_delivery_evidence(body) if action == 'list' && body.is_a?(Hash)
    body = add_chatwoot_label_fallbacks(body) if action == 'list' && body.is_a?(Hash)
    render json: body, status: response.status
  rescue RottaFollowUp::AdminClient::Error => e
    Rails.logger.error("[RottaFollowUp] #{e.class}: #{e.message}")
    render json: { ok: false, error: e.message }, status: :failed_dependency
  rescue StandardError => e
    Rails.logger.error("[RottaFollowUp] #{e.class}: #{e.message}")
    render json: { ok: false, error: 'Não foi possível comunicar com o painel de follow-up.' }, status: :failed_dependency
  end

  # Queue of the clients whose move is months away (RottaFollowUp::Future).
  def future
    queue = RottaFollowUp::Future.new(Current.account, Current.user)
    conversation = future_conversation if params[:conversation_id].present?
    case params[:act].to_s
    when 'list' then render json: { ok: true, rows: queue.list(conversation) }
    when 'set' then render json: { ok: true, row: queue.set(future_conversation, **params.permit(:date, :precision, :said).to_h.symbolize_keys.reverse_merge(date: nil, precision: 'none')) }
    when 'dispatch_now' then render json: { ok: true, row: queue.dispatch_now(future_conversation) }
    when 'cancel'
      queue.cancel(future_conversation)
      render json: { ok: true, rows: [] }
    else render json: { ok: false, error: 'Ação inválida.' }, status: :unprocessable_entity
    end
  rescue RottaFollowUp::Future::Refused => e
    render json: { ok: false, error: e.message }, status: :unprocessable_entity
  rescue RottaFollowUp::AdminClient::Error => e
    Rails.logger.error("[RottaFollowUp::Future] #{e.class}: #{e.message}")
    render json: { ok: false, error: e.message }, status: :failed_dependency
  end

  private

  def future_conversation
    @future_conversation ||= Current.account.conversations.find_by!(display_id: params[:conversation_id]).tap do |conversation|
      authorize conversation, :show?
    end
  end

  def list_snapshot_cache_key
    "rotta_follow_up:operational_snapshot:v1:#{Current.account.id}"
  end

  def legacy_list_snapshot_cache_key
    "rotta_follow_up:legacy_snapshot:v1:#{Current.account.id}"
  end

  def invalidate_list_snapshots
    Rails.cache.delete(list_snapshot_cache_key)
    Rails.cache.delete(legacy_list_snapshot_cache_key)
  end

  # Older open tabs still ask for the complete list. Preserve that contract,
  # but do not let each profile independently rebuild and enrich the queue.
  def legacy_list
    body = Rails.cache.fetch(legacy_list_snapshot_cache_key, expires_in: 10.seconds, race_condition_ttl: 10.seconds) do
      response = RottaFollowUp::AdminClient.request(action: 'list', account_id: Current.account.id)
      return render json: response.body, status: response.status unless response.success?

      scoped = scope_list_body(response.body)
      reconciled = reconcile_missing_follow_up_jobs(scoped)
      add_chatwoot_label_fallbacks(add_delivery_evidence(reconciled))
    end
    render json: body
  end

  def operational_snapshot(options = {})
    Rails.cache.delete(list_snapshot_cache_key) if options['force_refresh'] == true
    Rails.cache.fetch(list_snapshot_cache_key, expires_in: 10.seconds, race_condition_ttl: 10.seconds) do
      response = RottaFollowUp::AdminClient.request(action: 'list', account_id: Current.account.id, operational_only: true)
      raise RottaFollowUp::AdminClient::RequestError, admin_response_error(response) unless response.success?

      body = scope_list_body(response.body)
      body = reconcile_missing_follow_up_jobs(body)
      add_chatwoot_label_fallbacks(body)
    end
  end

  def conversation_list(options)
    id = options['conversation_id'].to_s
    unless id.match?(/\A\d{1,20}\z/)
      return render json: { ok: false, error: 'Conversa inválida.' }, status: :unprocessable_entity
    end
    conversation = Current.account.conversations.find_by(display_id: id)
    return render json: { ok: false, error: 'Conversa não encontrada.' }, status: :not_found unless conversation

    authorize conversation, :show?
    snapshot = operational_snapshot
    jobs = Array(snapshot['jobs']).select { |job| job['conversation_id'].to_s == id }
    body = snapshot.merge('jobs' => jobs, 'total' => jobs.length)
    render json: add_delivery_evidence(body)
  end

  def paginated_list(options)
    snapshot = operational_snapshot(options)
    body = RottaFollowUp::ListPage.new(snapshot, options.slice('page', 'per_page', 'search', 'view', 'stage', 'panel', 'panel_page')).call
    body = add_delivery_evidence(body)
    if body['panel_jobs'].present?
      panel = add_delivery_evidence(body.merge('jobs' => body['panel_jobs']))
      body['panel_jobs'] = panel['jobs']
    end
    render json: body
  end

  def remove_label(payload)
    conversation_id = payload['conversation_id'].presence
    requested_label = payload['label'].to_s.strip
    if conversation_id.blank? || requested_label.blank?
      return render json: { ok: false, error: 'Conversa e etiqueta são obrigatórias.' }, status: :unprocessable_entity
    end

    conversation = Current.account.conversations.find_by(display_id: conversation_id)
    return render json: { ok: false, error: 'Conversa não encontrada.' }, status: :not_found unless conversation

    if remote_job_id?(payload['job_id'])
      remote_job = authorize_remote_job(payload)
      return unless remote_job

      cancel_remote_job!(payload['job_id'], conversation_id: conversation_id) if mutable_remote_job?(remote_job)
    end

    current_labels = conversation.label_list
    updated_labels = current_labels.reject do |label|
      follow_up_label_key(label) == follow_up_label_key(requested_label)
    end
    removed = updated_labels.length != current_labels.length
    conversation.update_labels(updated_labels) if removed
    invalidate_list_snapshots

    render json: {
      ok: true,
      removed: removed,
      cancelled: remote_job_id?(payload['job_id']),
      conversation_id: conversation.display_id,
      labels: conversation.label_list
    }
  end

  def remote_job_id?(job_id)
    job_id.present? && !job_id.to_s.start_with?('pending:')
  end

  def authorize_remote_job(payload)
    job_id = payload['job_id'].to_s.strip
    conversation_id = payload['conversation_id'].to_s.strip
    if job_id.blank? || conversation_id.blank?
      render json: { ok: false, error: 'Job e conversa são obrigatórios.' }, status: :unprocessable_entity
      return nil
    end

    response = RottaFollowUp::AdminClient.request({
      action: 'list',
      account_id: Current.account.id,
      operational_only: true,
      job_id: job_id
    })
    remote_job = Array(response.body['jobs']).find do |job|
      job['job_id'].to_s == job_id &&
        job['account_id'].to_s == Current.account.id.to_s &&
        job['conversation_id'].to_s == conversation_id
    end

    unless remote_job
      render json: { ok: false, error: 'Job de follow-up não pertence a esta conta e conversa.' }, status: :not_found
      return nil
    end

    unless mutable_remote_job?(remote_job)
      render json: { ok: false, error: 'Este job de follow-up não está ativo para alteração.' }, status: :unprocessable_entity
      return nil
    end

    if %w[dispatch_now advance delay].include?(payload['action'].to_s) && indeterminate_send?(remote_job)
      render json: {
        ok: false,
        error: 'O envio deste follow-up é indeterminado e pode já ter sido entregue. Confirme a conversa antes de tentar novamente para evitar mensagem duplicada.'
      }, status: :conflict
      return nil
    end

    remote_job
  end

  def mutable_remote_job?(job)
    MUTABLE_REMOTE_STATUSES.include?(job['status'].to_s)
  end

  def indeterminate_send?(job)
    job['status'].to_s == 'failed_send' &&
      job['error_message'].to_s.match?(/envio indeterminado|timeout/i)
  end

  def cancel_remote_job!(job_id, conversation_id:)
    response = RottaFollowUp::AdminClient.request({
      action: 'cancel',
      job_id: job_id,
      conversation_id: conversation_id,
      account_id: Current.account.id
    })
    return if response.success?

    raise "O painel não confirmou o cancelamento da etiqueta (HTTP #{response.status})."
  end

  def scope_list_body(body)
    jobs = Array(body['jobs']).select do |job|
      job['account_id'].to_s == Current.account.id.to_s
    end
    cancelled_ids = jobs.select { |job| job['status'] == 'cancelled' }.map { |job| job['conversation_id'].to_s }
    if cancelled_ids.any?
      existing_ids = Current.account.conversations.where(display_id: cancelled_ids).pluck(:display_id).map(&:to_s).to_set
      jobs.reject! { |job| job['status'] == 'cancelled' && !existing_ids.include?(job['conversation_id'].to_s) }
    end
    body.merge('jobs' => jobs, 'total' => jobs.length)
  end

  # Chatwoot's labels are authoritative for enrollment. If an enrollment
  # webhook was lost, ask the worker to idempotently rebuild the scheduled job
  # for the single active non-instant stage, then fetch the queue again.
  def reconcile_missing_follow_up_jobs(body)
    jobs = Array(body['jobs'])
    reconcilable_titles = Current.account.labels.pluck(:title).select do |title|
      RECONCILABLE_STAGE_KEYS.include?(follow_up_label_key(title))
    end
    return body if reconcilable_titles.empty?

    active_jobs = jobs.select { |job| RECOVERY_ACTIVE_STATUSES.include?(job['status'].to_s) }
    manually_cancelled_ids = jobs.select { |job| job['status'] == 'cancelled' && job['error_message'] == 'cancelado pelo painel' }
                                .map { |job| job['conversation_id'].to_s }.to_set
    active_conversations = active_jobs.map { |job| job['conversation_id'].to_s }.to_set
    active_phones = active_jobs.filter_map { |job| phone_key(job['phone'] || job['phone_number'] || job['contact_phone']) }.to_set
    errors = body['reconciliation_errors'].is_a?(Hash) ? body['reconciliation_errors'].dup : {}
    candidates = Current.account.conversations
                        .tagged_with(reconcilable_titles, any: true)
                        .where.not(display_id: active_conversations.to_a + manually_cancelled_ids.to_a)
                        .includes(:contact, taggings: :tag)
                        .distinct
                        .filter_map do |conversation|
      active_labels = conversation.labels_for_display
      active_stages = active_labels.filter_map do |label|
        stage = follow_up_label_key(label)
        stage if FOLLOW_UP_STAGE_KEYS.include?(stage)
      end.uniq
      stage = active_stages.find { |candidate_stage| RECONCILABLE_STAGE_KEYS.include?(candidate_stage) }
      next unless stage

      conversation_id = conversation.display_id.to_s
      next if manually_cancelled_ids.include?(conversation_id)
      phone = conversation.contact&.phone_number
      normalized_phone = phone_key(phone)
      if active_stages.length != 1
        errors[conversation_id] = 'Reconciliação automática pausada: há mais de uma etiqueta de etapa ativa. Confira as etiquetas antes de continuar.'
        next
      end
      if normalized_phone.blank? || !normalized_phone.match?(/\A\d{10,15}\z/)
        errors[conversation_id] = 'Reconciliação automática pausada: o contato não tem um telefone válido para o follow-up.'
        next
      end

      has_operational_job = active_conversations.include?(conversation_id) || active_phones.include?(normalized_phone)
      next if has_operational_job

      cache_key = reconciliation_cache_key(conversation_id, stage)
      cached_result = Redis::Alfred.get(cache_key)
      if cached_result.present?
        errors[conversation_id] = cached_result == 'in_progress' ?
          'Reconciliação em andamento; aguardando confirmação da fila.' : cached_result
        next
      end

      {
        conversation: conversation,
        cache_key: cache_key,
        payload: {
          'conversation_id' => conversation_id,
          'account_id' => Current.account.id.to_s,
          'phone' => phone.to_s,
          'customer_name' => conversation.contact&.name.to_s,
          'stage_label' => stage,
          'active_labels' => [stage],
          'source_updated_at' => conversation.updated_at.iso8601(6)
        }
      }
    end

    duplicate_phone_candidates = candidates.group_by do |candidate|
      phone_key(candidate[:payload]['phone'])
    end.values.select { |phone_candidates| phone_candidates.length > 1 }.flatten
    unless duplicate_phone_candidates.empty?
      duplicate_phone_ids = duplicate_phone_candidates.map do |candidate|
        candidate[:payload]['conversation_id']
      end.to_set
      duplicate_phone_candidates.each do |candidate|
        conversation_id = candidate[:payload]['conversation_id']
        errors[conversation_id] = 'Reconciliação automática pausada: mais de uma conversa sem job usa o mesmo telefone. Confira a possível duplicidade antes de continuar.'
      end
      candidates.reject! do |candidate|
        duplicate_phone_ids.include?(candidate[:payload]['conversation_id'])
      end
    end

    return body.merge('reconciliation_errors' => errors) if candidates.empty?

    # The n8n reconciliation calls back into Rails for authoritative labels.
    # Waiting here ties up a web thread and can starve those callbacks (and chat
    # messages). Reserve each stage atomically, then reconcile off the web path.
    batch = candidates.first(MAX_RECONCILIATION_BATCH).select do |candidate|
      Redis::Alfred.set(candidate[:cache_key], 'in_progress', nx: true, ex: 120)
    end
    if batch.any?
      begin
        RottaFollowUpReconciliationJob.perform_later(Current.account.id, batch.map { |candidate| candidate[:payload] })
      rescue StandardError
        batch.each { |candidate| Redis::Alfred.delete_if_equals(candidate[:cache_key], 'in_progress') }
        raise
      end
      batch.each do |candidate|
        errors[candidate[:payload]['conversation_id']] = 'Reconciliação em andamento; aguardando confirmação da fila.'
      end
    end

    body.merge('reconciliation_errors' => errors)
  end

  def reconciliation_cache_key(conversation_id, stage)
    "rotta_follow_up:stage_reconcile:#{Current.account.id}:#{conversation_id}:#{stage}"
  end

  def admin_response_error(response)
    body = response.body.is_a?(Hash) ? response.body : {}
    message = body['error'].presence || body['message'].presence || body['detail'].presence
    return message.to_s.truncate(240) if message

    "O painel de follow-up recusou a reconciliação (HTTP #{response.status})."
  end

  def follow_up_label_key(label)
    label.to_s.parameterize.sub(/\A\d+-/, '')
  end

  def phone_key(value)
    digits = value.to_s.gsub(/\D/, '')
    digits.presence
  end

  # The worker can create the Chatwoot message before its Uazapi ACK arrives.
  # Keep the n8n status untouched, but expose the local message as auditable
  # evidence so the UI never presents a completed local send as an opaque
  # "processing" state.
  def add_delivery_evidence(body)
    jobs = body['jobs']
    return body unless jobs.is_a?(Array)

    conversation_ids = jobs.filter_map { |job| job['conversation_id'].presence }.uniq
    conversations = Current.account.conversations.where(display_id: conversation_ids).includes(taggings: :tag).index_by do |conversation|
      conversation.display_id.to_s
    end
    evidence_by_job = delivery_evidence_by_job(jobs, conversations)

    body['jobs'] = jobs.map do |job|
      conversation = conversations[job['conversation_id'].to_s]
      evidence = evidence_by_job[job['job_id'].to_s]
      active_labels = conversation ? conversation.labels_for_display : []
      enriched_job = job.merge('active_labels' => active_labels)
      evidence ? enriched_job.merge('delivery_evidence' => evidence) : enriched_job
    end
    body
  end

  # The external worker is the scheduling source of truth, but Chatwoot labels
  # are the operator's source of truth. If an old/lost webhook leaves a label
  # without a remote job, keep the conversation visible as a reconciliation
  # warning instead of silently showing an empty board. The fallback cannot
  # dispatch; operators may safely remove the label and a later webhook can
  # replace it with a real remote job.
  def add_chatwoot_label_fallbacks(body)
    jobs = Array(body['jobs'])
    label_titles = Current.account.labels.pluck(:title).select do |title|
      FOLLOW_UP_STAGE_KEYS.include?(follow_up_label_key(title))
    end
    return body if label_titles.empty?

    existing_keys = jobs.to_set do |job|
      stage = follow_up_label_key(job['current_label'].presence || job['source_label'])
      "#{job['conversation_id']}:#{stage}"
    end
    # A remote operational job is authoritative for the conversation. Chatwoot
    # can briefly retain the previous stage label while the label webhook and
    # the worker reconcile, so generating a fallback for every active label
    # would create a second, false card in the board.
    operational_conversation_ids = jobs.reject do |job|
      HISTORICAL_REMOTE_STATUSES.include?(job['status'].to_s)
    end.filter_map { |job| job['conversation_id'].presence&.to_s }.to_set
    operational_phone_keys = jobs.reject do |job|
      HISTORICAL_REMOTE_STATUSES.include?(job['status'].to_s)
    end.filter_map do |job|
      phone_key(job['phone'] || job['phone_number'] || job['contact_phone'])
    end.to_set

    fallback_jobs = Current.account.conversations
                                  .tagged_with(label_titles, any: true)
                                  .where.not(display_id: operational_conversation_ids.to_a)
                                  .includes(:contact, taggings: :tag)
                                  .distinct
                                  .flat_map do |conversation|
      next [] if operational_conversation_ids.include?(conversation.display_id.to_s)
      next [] if operational_phone_keys.include?(phone_key(conversation.contact&.phone_number))

      # Use the preloaded taggings: the cached string can retain a removed
      # stage after concurrent changes and create a false reconciliation error.
      active_labels = conversation.labels_for_display
      active_stage = active_labels.filter_map do |label|
        stage = follow_up_label_key(label)
        next unless FOLLOW_UP_STAGE_KEYS.include?(stage)
        next if existing_keys.include?("#{conversation.display_id}:#{stage}")

        stage
      end.first
      next [] unless active_stage

      # A conversation must occupy one current stage. If an old label is
      # still present while the webhook catches up, keep a single explicit
      # reconciliation row instead of multiplying ghost cards.
      error_message = body.dig('reconciliation_errors', conversation.display_id.to_s)
      [chatwoot_label_fallback(conversation, active_stage, active_labels, error_message: error_message)]
    end

    all_jobs = jobs + fallback_jobs
    body.merge('jobs' => all_jobs, 'total' => all_jobs.length)
  end

  def chatwoot_label_fallback(conversation, stage, active_labels, error_message: nil)
    fallback = {
      'job_id' => "pending:#{conversation.display_id}:#{stage}",
      'conversation_id' => conversation.display_id.to_s,
      'account_id' => Current.account.id.to_s,
      'customer_name' => conversation.contact&.name,
      'phone' => conversation.contact&.phone_number,
      'source_label' => stage,
      'current_label' => stage,
      'status' => 'sync_failed',
      'pending_enrollment' => true,
      'active_labels' => active_labels,
      'reconciliation_source' => 'chatwoot_label'
    }
    fallback['error_message'] = error_message if error_message.present?
    fallback
  end

  def delivery_evidence_by_job(jobs, conversations)
    # One bounded query per page, each branch taking only the first eligible
    # message. Legacy unpaginated callers are split into the same small batches.
    queries = jobs.filter_map do |job|
      conversation = conversations[job['conversation_id'].to_s]
      scheduled_at = parse_time(job['scheduled_at'])
      next unless conversation && scheduled_at

      recent = conversation.messages.where(message_type: :outgoing, private: false)
                           .where('created_at >= ?', scheduled_at - 5.minutes).order(created_at: :desc).limit(20)
                           .select('messages.*', "#{Message.connection.quote(job['job_id'].to_s)} AS rotta_job_id")
      Message.from("(#{recent.to_sql}) AS messages").where('messages.created_at >= ?', scheduled_at).limit(1).to_sql
    end
    queries.each_slice(50).flat_map do |batch|
      Message.find_by_sql(batch.map { |sql| "(#{sql})" }.join(' UNION ALL '))
    end.to_h do |message|
      [message['rotta_job_id'], delivery_evidence_for(message)]
    end
  end

  def delivery_evidence_for(message)
    attributes = message.additional_attributes.is_a?(Hash) ? message.additional_attributes : {}
    content_attributes = message.content_attributes.is_a?(Hash) ? message.content_attributes : {}
    provider_status = attributes['uazapi_status'] || attributes['uazapiStatus'] ||
                      content_attributes['uazapi_status'] || content_attributes['uazapiStatus']

    {
      'message_id' => message.id,
      'created_at' => message.created_at.iso8601,
      'status' => message.status,
      'source_id' => message.source_id,
      'provider_status' => provider_status,
      'content_preview' => message.content.to_s.truncate(160)
    }
  end

  def parse_time(value)
    Time.iso8601(value.to_s)
  rescue ArgumentError, TypeError
    nil
  end
end
