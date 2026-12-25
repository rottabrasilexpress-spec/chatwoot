class Rotta::AutomaticLabels::Processor
  CONTACT_STAGES = %w[primeiro-contato segundo-contato terceiro-contato ultimo-contato contato-instantaneo].freeze
  BUDGET_STAGES = %w[kelvin orcamento-feito orcamento-tentativa-2 orcamento-tentativa-3 orcamento-tentativa-4
                     orcamento-5-dias orcamento-10-dias orcamento-15-dias orcamento-instantaneo mudanca-futura].freeze
  ARCHIVED_LABELS = %w[arquivado arquivados].freeze
  CAIO_LABEL = 'caio-atencao'.freeze
  # Reasons a new value answers. The calculator takes Caio Atenção off when it
  # sends a discount or adjustment card, unless the reason is another one (a
  # document, a complaint...): "Preparar saída da Caio Atenção" in n8n.
  PRICE_REASONS = %w[negociacao duvida_comercial interesse revisao_orcamento quer_fechar quer_fechar_com_empecilho
                     aceite sem_resposta retorno_arquivado audio ia].freeze
  # Reasons a worse one replaces: a client here because of a document who now
  # cancels, moves the date, complains or asks for a person.
  MILD_REASONS = %w[documento comprovante pagamento contrato].freeze
  WORSE_REASONS = %w[reclamacao remarcacao pediu_atendente].freeze
  # How long a question asked after the quote may wait before Caio is called.
  UNANSWERED_MINUTES = 30
  # The assistant may answer an audio in several messages: wait for all of them.
  AUDIO_REVIEW_DELAY = 45.seconds
  # A closed client's voice note is transcribed once its file is synced.
  CLOSED_VOICE_DELAY = 25.seconds
  # A client who returns often sends several messages in a row: the assistant
  # gets them together.
  ARCHIVE_RESUME_DELAY = 15.seconds

  def initialize(message)
    @message = message
    @conversation = message.conversation
    @account = message.account
    @settings = Rotta::AutomaticLabels::Settings.for(@account)
  end

  def perform
    return unless @conversation && @account

    revised = incoming? && !@message.private? && @settings['kelvin'] && apply_budget_revision
    apply_first_contact if @settings['first_contact'] && incoming? && !revised
    apply_kelvin if @settings['kelvin'] && outgoing? && pre_budget?(@message.content)
    client = incoming? && !@message.private?
    resumed = @settings['caio_attention'] && client && apply_archive_resume
    if @settings['caio_attention'] && client && !resumed
      apply_caio_attention
      apply_archive_ai_on
    end
    schedule_closed_voice if @settings['caio_attention'] && client && !resumed
    schedule_rejection_archive if @settings['rejection_archive'] && client && !resumed
    schedule_route_decline_archive if @settings['rejection_archive'] && outgoing?
    schedule_audio_review if @settings['caio_attention'] && outgoing? && !@message.private?
  rescue StandardError => e
    record('processor', 'failed', e.message, error_class: e.class.name)
    raise
  end

  # Runs UNANSWERED_MINUTES after a question the decision let pass: if nobody
  # answered it, Caio is called. Caio Atenção is only ever removed by a person.
  def check_unanswered
    return unless @conversation && @account && @settings['caio_attention']
    return if @conversation.rotta_archived? || caio_label_present?
    return if @account.rotta_automatic_label_logs.exists?(event_key: "#{@message.id}:caio_unanswered")

    answered = @conversation.messages.where(message_type: :outgoing, private: false).where.not(status: :failed)
                            .where('messages.created_at > ?', @message.created_at).exists?
    return record('caio_unanswered', 'skipped', nil, 'reason' => 'answered') if answered

    decision = Rotta::AutomaticLabels::CaioDecision.new(@message)
    # Several messages in a row are read once, with the first one.
    return record('caio_unanswered', 'skipped', nil, 'reason' => 'lida_com_a_anterior') if decision.closed_statement? && already_read?

    outcome = decision.unanswered_outcome(UNANSWERED_MINUTES)
    return record('caio_unanswered', 'skipped', nil, outcome.log_metadata) unless outcome.apply?

    apply_caio_outcome(outcome, 'caio_unanswered')
  end

  # Runs for a client audio once the assistant answered it: the answer tells
  # what the client said, without transcribing the audio again.
  def review_audio
    return unless @conversation && @account && @settings['caio_attention']
    # Archived meanwhile (a refusal in the audio): Caio would take it out of the archive.
    return if caio_label_present? || @conversation.rotta_archived?
    return if @account.rotta_automatic_label_logs.exists?(event_key: "#{@message.id}:caio_audio")

    outcome = Rotta::AutomaticLabels::CaioDecision.new(@message).audio_reply_outcome
    return apply_caio_outcome(outcome, 'caio_audio') if outcome.apply?

    record('caio_audio', 'skipped', nil, outcome.log_metadata)
  end

  # Runs for a closed client's voice note: giving up by voice must reach a
  # person too, even with the assistant off.
  def review_closed_voice
    return unless @conversation && @account && @settings['caio_attention']
    return if caio_label_present? || @conversation.rotta_archived?
    return if @account.rotta_automatic_label_logs.exists?(event_key: "#{@message.id}:caio_closed_voice")

    spoken = Rotta::AutomaticLabels::RejectionArchive.new(@message).spoken_text
    return wait_for_closed_voice if spoken.nil?

    outcome = Rotta::AutomaticLabels::CaioDecision.new(@message).closed_voice_outcome(spoken)
    return apply_caio_outcome(outcome, 'caio_closed_voice') if outcome.apply?

    record('caio_closed_voice', 'skipped', nil, outcome.log_metadata)
  rescue Rotta::OpenRouterTranscriber::Error, ActiveStorage::FileNotFoundError => e
    record('caio_closed_voice', 'skipped', nil, 'reason' => 'transcricao_falhou', 'erro' => e.message.first(240))
  end

  # Runs ARCHIVE_RESUME_DELAY after an archived client went back to the
  # assistant: takes the assistant off pause in n8n and has it answer what the
  # client wrote since.
  def dispatch_archive_resume
    return unless @conversation && @account
    return unless @account.rotta_automatic_label_logs.exists?(event_key: ["#{@message.id}:archive_resume", "#{@message.id}:archive_ai_on"],
                                                              status: 'applied')
    return if @account.rotta_automatic_label_logs.exists?(event_key: "#{@message.id}:archive_resume_dispatch")

    @conversation.reload
    return record('archive_resume_dispatch', 'skipped', nil, 'reason' => 'arquivado_de_novo') if @conversation.rotta_archived?

    later = @conversation.messages.where(message_type: :outgoing, private: false).where.not(status: :failed)
                         .where('(messages.created_at, messages.id) > (?, ?)', @message.created_at, @message.id)
    return record('archive_resume_dispatch', 'skipped', nil, 'reason' => 'ja_respondido') if later.exists?

    remote_jid = RottaAiStatus::RemoteJid.for(@conversation)
    return record('archive_resume_dispatch', 'skipped', nil, 'reason' => 'sem_whatsapp') unless remote_jid&.end_with?('@s.whatsapp.net')

    text = archive_resume_text
    answer = RottaAiStatus::ResumeClient.new.resume(conversation_id: @conversation.display_id, remote_jid: remote_jid, text: text)
    record('archive_resume_dispatch', 'applied', nil, 'lines' => text.lines.size, 'n8n' => answer.slice('status', 'scopes'))
  end

  private

  def incoming?
    @message.message_type == 'incoming' && @message.content_type == 'text'
  end

  def outgoing?
    @message.message_type == 'outgoing' && @message.content_type == 'text'
  end

  def apply_first_contact
    return record('first_contact', 'skipped', nil, reason: 'not_first_inbound') if prior_incoming_exists?

    mutate_labels('first_contact', add: 'primeiro-contato')
  end

  def apply_kelvin
    mutate_labels('kelvin', add: 'kelvin', remove: 'primeiro-contato')
  end

  # A revision request after a quote goes back to the assistant, which
  # collects the changes and sends a new pre-quote. KELVIN comes with that
  # pre-quote (apply_kelvin), never with the request itself. Returns true
  # so the request is not taken for a first contact.
  def apply_budget_revision
    analysis = Rotta::AutomaticLabels::CaioRules.analyze(@message.content)
    return false unless analysis.categories.include?('revisao_orcamento')

    @conversation.with_lock do
      labels = canonical_labels
      final_quote = @conversation.messages.outgoing.where(private: false, content_type: :text).where.not(status: :failed)
                                 .where('content ~* ?', 'or[çc]amento (final|atualizado)[[:space:]]*[-—][[:space:]]*rotta')
                                 .reorder(created_at: :desc, id: :desc).pick(:created_at, :id)
      next false if (labels & BUDGET_STAGES).empty? && final_quote.nil?
      # A delayed or replayed event must not reopen a revision already superseded by a final quote.
      next true if final_quote && (final_quote <=> [@message.created_at, @message.id]).positive?
      next true if @account.rotta_automatic_label_logs.exists?(event_key: "#{@message.id}:budget_revision")

      record('budget_revision', 'skipped', nil, 'reason' => 'aguarda_pre_orcamento', 'labels' => @conversation.label_list.to_a)
      true
    end
  end

  # An archived client still before the quote goes back to the assistant
  # (see ArchiveResume). Returns true when it did, so Caio is not called.
  def apply_archive_resume
    return false if caio_label_present?

    logs = @account.rotta_automatic_label_logs.where(event_key: "#{@message.id}:archive_resume")
    return logs.where(status: 'applied').exists? if logs.exists?

    result = Rotta::AutomaticLabels::ArchiveResume.new(@message).call
    return false unless result

    @archive_result = result
    unless result.resume?
      record('archive_resume', 'skipped', nil, result.log_metadata)
      return false
    end

    return false unless apply_archive_resume_labels(result)

    Rotta::ArchiveResumeJob.set(wait: ARCHIVE_RESUME_DELAY).perform_later(@message.id)
    true
  end

  # An archived client in the contact or quote trail who left the archive
  # through Caio (closing, negotiation, a new quote, media) gets the assistant
  # back too, even if a person paused it with "att, rotta". Thanks or a
  # refusal keep the archive, so the assistant stays off. A closed client
  # stays with the people.
  def apply_archive_ai_on
    return unless @archive_result && Rotta::AutomaticLabels::ArchiveResume::STAGE_FOR_TRAIL.key?(@archive_result.trail)
    return if @account.rotta_automatic_label_logs.exists?(event_key: "#{@message.id}:archive_ai_on")

    caio = @account.rotta_automatic_label_logs.find_by(event_key: "#{@message.id}:caio_attention", status: 'applied')
    return unless caio && caio.metadata.to_h['recovered_from_archive'] == true

    record('archive_ai_on', 'applied', nil, @archive_result.log_metadata.merge('reason' => 'saiu_do_arquivado_pelo_caio'))
    Rotta::ArchiveResumeJob.set(wait: ARCHIVE_RESUME_DELAY).perform_later(@message.id)
  end

  def apply_archive_resume_labels(result)
    @conversation.with_lock do
      @conversation.reload
      archived_here = result.archived == @conversation
      if (archived_here && !@conversation.rotta_archived?) || caio_label_present?
        record('archive_resume', 'skipped', nil, result.log_metadata.merge('reason' => 'mudou_antes_de_aplicar'))
        next false
      end

      stage_title = account_label_title(result.stage) || raise("Etiqueta #{result.stage} não foi encontrada nesta conta.")
      kept = @conversation.label_list.to_a.reject { |label| ARCHIVED_LABELS.include?(canonical(label)) }
      attributes = (@conversation.additional_attributes || {}).deep_dup
      attributes['rotta_archive_resume'] = result.to_attributes(@message)
      @conversation.additional_attributes = attributes
      @conversation.update_labels((kept + [stage_title]).uniq)
      @conversation.reload
      raise 'A confirmação autoritativa das etiquetas falhou.' unless @conversation.label_list.include?(stage_title)

      record('archive_resume', 'applied', nil, result.log_metadata.merge('labels' => @conversation.label_list))
      true
    end
  end

  # What the client wrote since they returned, for the assistant to answer.
  # A voice note or a photo is already in the assistant's memory: it is named.
  def archive_resume_text
    names = { 'audio' => 'um áudio', 'image' => 'uma imagem', 'video' => 'um vídeo', 'file' => 'um arquivo' }
    @conversation.messages.where(message_type: :incoming, private: false)
                 .where('(messages.created_at, messages.id) >= (?, ?)', @message.created_at, @message.id)
                 .reorder(:created_at, :id).limit(20).filter_map do |message|
      content = Rotta::AutomaticLabels::CaioRules.clean(message.content).strip
      content = '' if content.match?(Rotta::AutomaticLabels::CaioDecision::AUDIO_PLACEHOLDER)
      media = message.attachments.map { |attachment| names[attachment.file_type.to_s] }.compact.uniq
      next content.presence if media.empty?

      [content.presence, "[O cliente enviou #{media.join(' e ')}]"].compact.join(' ')
    end.join("\n").first(RottaAiStatus::ResumeClient::MAX_TEXT_CHARS)
  end

  def apply_caio_attention
    return if @account.rotta_automatic_label_logs.exists?(event_key: "#{@message.id}:caio_attention")
    return note_waiting if caio_label_present?

    outcome = Rotta::AutomaticLabels::CaioDecision.new(@message).call
    if outcome.apply?
      apply_caio_outcome(outcome, 'caio_attention')
    else
      record('caio_attention', 'skipped', nil, outcome.log_metadata)
      schedule_unanswered_check if outcome.wait_for_reply
    end
  end

  # The client was here because of the price and now sent a document, asked for
  # a person or complained: that becomes the reason, or the discount card would
  # take the label off with nobody having seen it.
  def note_waiting
    current = (@conversation.additional_attributes || {})['rotta_caio_attention'].to_h['category']
    replaceable = current.blank? || (PRICE_REASONS + MILD_REASONS).include?(current)
    outcome = Rotta::AutomaticLabels::CaioDecision.new(@message).waiting_outcome if replaceable
    outcome = nil if MILD_REASONS.include?(current) && WORSE_REASONS.exclude?(outcome&.category)
    return record('caio_attention', 'no_op', nil, 'reason' => 'already_applied') unless outcome&.apply?

    noted = @conversation.with_lock do
      @conversation.reload
      next false unless caio_label_present?

      attributes = (@conversation.additional_attributes || {}).deep_dup
      attributes['rotta_caio_attention'] = outcome.to_attributes(@message)
      @conversation.update!(additional_attributes: attributes)
      record('caio_attention', 'no_op', nil, outcome.log_metadata.merge('reason' => 'motivo_anotado'))
      true
    end
    # The label left in the meantime: this calls Caio again.
    apply_caio_outcome(outcome, 'caio_attention') unless noted
  end

  # Adds Caio Atenção and keeps why on the conversation, for the side panel.
  # An archived conversation leaves the archive: the archive keeps only its
  # own label, so the client could not carry Caio Atenção there.
  def apply_caio_outcome(outcome, key)
    @conversation.with_lock do
      @conversation.reload
      next record(key, 'no_op', nil, 'reason' => 'already_applied') if caio_label_present?

      caio_title = account_label_title(CAIO_LABEL) || raise("Etiqueta #{CAIO_LABEL} não foi encontrada nesta conta.")
      kept = @conversation.label_list.to_a.reject { |label| ARCHIVED_LABELS.include?(canonical(label)) }
      attributes = (@conversation.additional_attributes || {}).deep_dup
      attributes['rotta_caio_attention'] = outcome.to_attributes(@message)
      @conversation.additional_attributes = attributes
      @conversation.update_labels((kept + [caio_title]).uniq)
      @conversation.reload
      raise 'A confirmação autoritativa das etiquetas falhou.' unless @conversation.label_list.include?(caio_title)

      record(key, 'applied', nil, outcome.log_metadata.merge('labels' => @conversation.label_list))
    end
  end

  # On the first company message after a client audio that waits for it.
  def schedule_audio_review
    pending = @account.rotta_automatic_label_logs
                      .where(conversation_id: @conversation.id, automation_key: 'caio_attention', status: 'skipped')
                      .where("metadata->>'reason' = ?", Rotta::AutomaticLabels::CaioDecision::AUDIO_PENDING)
                      .where('created_at > ?', Rotta::AutomaticLabels::CaioDecision::AUDIO_REPLY_WINDOW.ago)
                      .order(created_at: :desc).first
    return unless pending&.message
    return if @account.rotta_automatic_label_logs.exists?(event_key: "#{pending.message_id}:caio_audio")

    earlier_reply = @conversation.messages.where(message_type: :outgoing, private: false).where.not(status: :failed)
                                 .where('messages.created_at > ?', pending.message.created_at)
                                 .where('(messages.created_at, messages.id) < (?, ?)', @message.created_at, @message.id)
    return if earlier_reply.exists?

    Rotta::CaioAudioReviewJob.set(wait: AUDIO_REVIEW_DELAY).perform_later(pending.message_id)
  end

  def schedule_closed_voice
    return unless canonical_labels.intersect?(Rotta::AutomaticLabels::CaioDecision::CLOSED_STAGES)
    return if caio_label_present? || !Rotta::AutomaticLabels::RejectionArchive.audio?(@message)

    Rotta::ClosedVoiceReviewJob.set(wait: CLOSED_VOICE_DELAY).perform_later(@message.id)
  end

  # Not synced yet: looks again later and logs nothing, so the retry decides.
  def wait_for_closed_voice
    archive = Rotta::AutomaticLabels::RejectionArchive
    return record('caio_closed_voice', 'skipped', nil, 'reason' => 'audio_sem_arquivo') if @message.created_at < archive::AUDIO_WAIT.ago

    Rotta::ClosedVoiceReviewJob.set(wait: archive::AUDIO_RETRY).perform_later(@message.id)
  end

  # A message that reads as a final refusal: RejectionArchive reads the whole
  # conversation a little later and decides (it is never decided here).
  def schedule_rejection_archive
    return unless Rotta::AutomaticLabels::RejectionArchive.candidate?(@message)

    Rotta::RejectionArchiveJob.set(wait: Rotta::AutomaticLabels::RejectionArchive::DELAY).perform_later(@message.id)
  end

  # The company said it does not serve the route (same city or too close):
  # RouteDeclineArchive archives the client a little later.
  def schedule_route_decline_archive
    return unless Rotta::AutomaticLabels::RouteDeclineArchive.candidate?(@message)

    Rotta::RouteDeclineArchiveJob.set(wait: Rotta::AutomaticLabels::RouteDeclineArchive::DELAY).perform_later(@message.id)
  end

  def schedule_unanswered_check
    Rotta::CaioAttentionReplyCheckJob.set(wait: UNANSWERED_MINUTES.minutes).perform_later(@message.id)
  end

  def already_read?
    logs = @account.rotta_automatic_label_logs.where(conversation: @conversation, automation_key: 'caio_unanswered')
    logs.where('created_at > ?', @message.created_at)
        .any? { |log| log.metadata.to_h['reason'] == Rotta::AutomaticLabels::CaioDecision::READ_WITHOUT_NEED }
  end

  def caio_label_present?
    canonical_labels.include?(CAIO_LABEL)
  end

  def prior_incoming_exists?
    @account.messages
            .where(message_type: :incoming, sender_type: 'Contact', sender_id: @conversation.contact_id)
            .where.not(id: @message.id)
            .exists?
  end

  def mutate_labels(key, add:, remove: nil)
    @conversation.with_lock do
      mutate_labels_locked(key, add:, remove:)
    end
  end

  def mutate_labels_locked(key, add:, remove: nil)
    current = @conversation.label_list.to_a
    add_titles = Array(add).map do |slug|
      account_label_title(slug) || raise("Etiqueta #{slug} não foi encontrada nesta conta.")
    end

    updated = (current + add_titles).uniq
    if remove
      remove_title = account_label_title(remove)
      updated -= [remove_title] if remove_title
    end
    return record(key, 'no_op', nil, labels: current) if updated.sort == current.sort

    @conversation.update_labels(updated)
    @conversation.reload
    unless (add_titles - @conversation.label_list).empty? && (!remove_title || !@conversation.label_list.include?(remove_title))
      raise 'A confirmação autoritativa das etiquetas falhou.'
    end

    record(key, 'applied', nil, labels: @conversation.label_list)
  end

  def account_label_title(slug)
    @account.labels.find { |label| canonical(label.title) == slug }&.title
  end

  def canonical_labels
    @conversation.label_list.map { |label| canonical(label) }
  end

  def canonical(value)
    I18n.transliterate(value.to_s).downcase.gsub(/[^a-z0-9]+/, '-').gsub(/^-|-$/, '').sub(/\A\d+-/, '')
  end

  # Same rule as the n8n "KELVIN automático" workflow: see PreBudgetDetector.
  def pre_budget?(content)
    Rotta::AutomaticLabels::PreBudgetDetector.match?(content)
  end

  def record(key, status, error = nil, metadata = {})
    RottaAutomaticLabelLog.create_with(
      account: @account, conversation: @conversation, message: @message,
      automation_key: key, status: status, error_message: error, metadata: metadata
    ).find_or_create_by!(account: @account, event_key: "#{@message.id}:#{key}")
  rescue ActiveRecord::RecordNotUnique
    nil
  end
end
