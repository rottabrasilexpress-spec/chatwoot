# What the Processor does with a client who writes while archived: the assistant
# answers him there, and the label only comes off when ArchiveResume says he is
# back to his move. Included by the Processor, which gives it the message, the
# label helpers and the log.
module Rotta::AutomaticLabels::ArchivedClient
  # A client who returns often sends several messages in a row: the assistant
  # gets them together.
  ARCHIVE_RESUME_DELAY = 15.seconds
  # A person wrote to the archived client this recently: the person answers
  # first, and the assistant only comes in when nobody did.
  ARCHIVE_HUMAN_WINDOW = 12.hours
  ARCHIVE_HUMAN_FIRST = 20.minutes
  ARCHIVE_SAME_TALK = 5.minutes
  # An archived client's voice note is transcribed once its file is synced.
  ARCHIVE_VOICE_DELAY = 20.seconds
  # The assistant may answer a photo in several messages: wait for all of them.
  ARCHIVE_REVIEW_DELAY = 45.seconds
  # Another company's robot can talk to the assistant for hours, and nobody
  # looks at the archive: past this many messages of hers in a day she stops,
  # and the conversation goes back to where the team sees it.
  ARCHIVE_TALK_LIMIT = 12
  ARCHIVE_TALK_WINDOW = 24.hours
  # What the client wrote while archived and the assistant has to answer.
  ARCHIVE_ANSWERED_KEYS = %w[archive_resume archive_ai_on archive_reply].freeze

  # Runs ARCHIVE_VOICE_DELAY after an archived client sent a voice note: what
  # it says decides, like a written message.
  def review_archived_voice
    return unless @conversation && @account && @settings['caio_attention'] && !archive_judged?

    archive = Rotta::AutomaticLabels::RejectionArchive
    spoken = archive.new(@message).spoken_text
    if spoken.nil? && @message.created_at >= archive::AUDIO_WAIT.ago
      return Rotta::ArchivedVoiceJob.set(wait: archive::AUDIO_RETRY).perform_later(@message.id)
    end

    apply_archive_message(spoken: spoken.to_s)
  rescue Rotta::OpenRouterTranscriber::Error, ActiveStorage::FileNotFoundError
    # Nobody could hear it here: the assistant does, and the label stays.
    apply_archive_message(spoken: '')
  end

  # Runs once the assistant answered a photo or a video of an archived client:
  # the answer tells whether he is sending what he will move.
  def review_archive_reply
    return unless @conversation && @account && @settings['caio_attention']
    return if caio_label_present? || !@conversation.rotta_archived?
    return if @account.rotta_automatic_label_logs.exists?(event_key: "#{@message.id}:archive_review")

    reply = company_messages_after.reorder(:created_at, :id).limit(Rotta::AutomaticLabels::CaioDecision::AUDIO_REPLY_MESSAGES)
                                  .pluck(:content).join(' ')
    result = Rotta::AutomaticLabels::ArchiveResume.new(@message).after_reply(reply)
    return record('archive_review', 'skipped', nil, 'reason' => 'continua_arquivado') unless result

    leave_archive(result, 'archive_review')
  end

  # Runs ARCHIVE_RESUME_DELAY after an archived client wrote: takes the
  # assistant off pause in n8n and has it answer what the client wrote since.
  def dispatch_archive_resume
    return unless @conversation && @account

    answered = @account.rotta_automatic_label_logs.where(event_key: ARCHIVE_ANSWERED_KEYS.map { |key| "#{@message.id}:#{key}" }, status: 'applied')
                       .pluck(:automation_key)
    return if answered.empty?
    return if @account.rotta_automatic_label_logs.exists?(event_key: "#{@message.id}:archive_resume_dispatch")

    @conversation.reload
    if @conversation.rotta_archived? && answered.exclude?('archive_reply')
      return record('archive_resume_dispatch', 'skipped', nil, 'reason' => 'arquivado_de_novo')
    end

    later = @conversation.messages.where(message_type: :outgoing, private: false).where.not(status: :failed)
                         .where('(messages.created_at, messages.id) > (?, ?)', @message.created_at, @message.id)
    return record('archive_resume_dispatch', 'skipped', nil, 'reason' => 'ja_respondido') if later.exists?

    remote_jid = RottaAiStatus::RemoteJid.for(@conversation)
    return record('archive_resume_dispatch', 'skipped', nil, 'reason' => 'sem_whatsapp') unless remote_jid&.end_with?('@s.whatsapp.net')
    # Off pause already, the assistant got the message itself: asking again
    # would answer the client twice.
    return record('archive_resume_dispatch', 'skipped', nil, 'reason' => 'ia_ja_ligada') if assistant_on?(remote_jid)

    text = archive_resume_text
    answer = RottaAiStatus::ResumeClient.new.resume(conversation_id: @conversation.display_id, remote_jid: remote_jid, text: text)
    record('archive_resume_dispatch', 'applied', nil, 'lines' => text.lines.size, 'n8n' => answer.slice('status', 'scopes'))
  end

  private

  # A client who wrote while archived (see ArchiveResume). Returns true when it
  # was handled here; a client who had closed follows the normal path.
  def apply_archive_message(spoken: nil)
    return false if caio_label_present?
    return true if archive_judged? || stop_long_archive_talk

    result = Rotta::AutomaticLabels::ArchiveResume.new(@message, spoken: spoken).call
    return false if result.nil? || result.action == :people

    case result.action
    when :listen then Rotta::ArchivedVoiceJob.set(wait: ARCHIVE_VOICE_DELAY).perform_later(@message.id)
    when :leave then back_to_trail(result)
    when :caio then archive_to_caio(result)
    when :reply then reply_in_archive(result)
    else record('archive_resume', 'skipped', nil, result.log_metadata)
    end
    true
  end

  def stop_long_archive_talk
    return false unless @conversation.rotta_archived? && long_archive_talk?

    result = archive_trail
    return false if result.nil? || result.stage.nil?

    result.reason = 'conversa_longa_no_arquivado'
    leave_archive(result, 'archive_long_talk')
    pause_assistant
    true
  end

  # Only what the assistant sent since the client was archived: a person may
  # talk as long as needed.
  def long_archive_talk?
    archived_at = @conversation.additional_attributes.to_h['rotta_archived_at'].presence
    since = [archived_at && Time.zone.parse(archived_at.to_s), ARCHIVE_TALK_WINDOW.ago].compact.max
    sent = @conversation.messages.where(message_type: :outgoing, private: false).where.not(status: :failed)
                        .where('messages.created_at > ?', since).reorder(id: :desc).limit(ARCHIVE_TALK_LIMIT * 3).to_a
    sent.count { |message| !Rotta::AutomaticLabels::RejectionArchive.human?(message) } >= ARCHIVE_TALK_LIMIT
  end

  def pause_assistant
    remote_jid = RottaAiStatus::RemoteJid.for(@conversation)
    return unless remote_jid&.end_with?('@s.whatsapp.net')

    RottaAiStatus::PauseClient.new.set(conversation_id: @conversation.display_id, remote_jid: remote_jid, state: 'blocked',
                                       request_id: SecureRandom.uuid)
  rescue RottaAiStatus::PauseClient::Error => e
    Rails.logger.warn("[Rotta::ArchivedClient] pause conversation=#{@conversation.display_id} error=#{e.message}")
  end

  def archive_judged?
    keys = %w[archive_resume archive_reply archive_ai_on].map { |key| "#{@message.id}:#{key}" }
    @account.rotta_automatic_label_logs.exists?(event_key: keys)
  end

  # From here on he is like the others: a question about the quote that nobody
  # answers calls Caio.
  def back_to_trail(result)
    return unless leave_archive(result, 'archive_resume')

    schedule_archive_answer
    asked = Rotta::AutomaticLabels::CaioRules.analyze(@message.content).question
    schedule_unanswered_check if asked && result.trail == 'orcamento'
  end

  # The assistant answers and the label stays. A conversation of its own (the
  # archived one is another) has no label to keep: it goes to its trail.
  def reply_in_archive(result)
    return back_to_trail(result) unless result.archived == @conversation

    record('archive_reply', 'applied', nil, result.log_metadata)
    schedule_archive_answer
    schedule_unanswered_check
  end

  # Leaving the archive through Caio gives the client the assistant back too,
  # even if it was off.
  def archive_to_caio(result)
    apply_caio_outcome(result.caio, 'caio_attention')
    record('archive_ai_on', 'applied', nil, result.log_metadata.merge('reason' => 'saiu_do_arquivado_pelo_caio'))
    schedule_archive_answer
  end

  # One answer for several messages in a row: the job of the first one reads
  # them all. A person who has just written to the client answers first.
  def schedule_archive_answer
    pending = @account.rotta_automatic_label_logs
                      .where(conversation: @conversation, automation_key: ARCHIVE_ANSWERED_KEYS, status: 'applied')
                      .where('created_at > ?', ARCHIVE_RESUME_DELAY.ago).where.not(message_id: @message.id)
    return if pending.exists?

    wait = person_talking? ? ARCHIVE_HUMAN_FIRST : ARCHIVE_RESUME_DELAY
    Rotta::ArchiveResumeJob.set(wait: wait).perform_later(@message.id)
  end

  def person_talking?
    last = @conversation.messages.where(message_type: :outgoing, private: false).where.not(status: :failed)
                        .where('messages.created_at > ?', ARCHIVE_HUMAN_WINDOW.ago).reorder(created_at: :desc, id: :desc).first
    last.present? && Rotta::AutomaticLabels::RejectionArchive.human?(last)
  end

  # The state n8n keeps. Unknown is not "off" once the assistant already
  # answered in this archive: better to look again than to answer twice.
  def assistant_on?(remote_jid)
    state = RottaAiStatus::Client.new.statuses_for([remote_jid])[remote_jid]
    return state == 'active' if state

    archived_at = @conversation.additional_attributes.to_h['rotta_archived_at']
    return false if archived_at.blank?

    answered = @account.rotta_automatic_label_logs
                       .where(conversation: @conversation, automation_key: 'archive_resume_dispatch', status: 'applied')
                       .where('created_at > ?', Time.zone.parse(archived_at.to_s)).exists?
    raise RottaAiStatus::ResumeClient::Error, 'Estado da IA indisponível' if answered

    false
  end

  # Nobody answered an archived client, the assistant included: he goes back
  # to his trail, where the team sees him. Caio is not called for that.
  def release_unanswered_archive
    return unless @conversation.rotta_archived?
    return if @account.rotta_automatic_label_logs.exists?(event_key: "#{@message.id}:archive_unanswered")
    return record('archive_unanswered', 'skipped', nil, 'reason' => 'answered') if company_messages_after.exists?

    result = archive_trail
    return if result.nil? || result.stage.nil?
    # A thanks, or somebody asking not to be contacted: his trail would charge him.
    return record('archive_unanswered', 'skipped', nil, 'reason' => 'sem_pedido') if result.action == :quiet && !voice_note?

    result.reason = 'sem_resposta_no_arquivado'
    leave_archive(result, 'archive_unanswered')
  end

  # Where he goes back to, by the rules alone. A voice note is not heard again.
  def archive_trail
    Rotta::AutomaticLabels::ArchiveResume.new(@message, llm: false, spoken: (voice_note? ? '' : nil)).call
  end

  def voice_note?
    Rotta::AutomaticLabels::RejectionArchive.audio?(@message)
  end

  def answered_in_archive?
    @account.rotta_automatic_label_logs.exists?(event_key: "#{@message.id}:archive_reply", status: 'applied')
  end

  def company_messages_after
    @conversation.messages.where(message_type: :outgoing, private: false).where.not(status: :failed)
                 .where('(messages.created_at, messages.id) > (?, ?)', @message.created_at, @message.id)
  end

  # Takes the archive label off and puts the trail's one. Returns true when
  # it did.
  def leave_archive(result, key)
    @conversation.with_lock do
      @conversation.reload
      archived_here = result.archived == @conversation
      if (archived_here && !@conversation.rotta_archived?) || caio_label_present?
        record(key, 'skipped', nil, result.log_metadata.merge('reason' => 'mudou_antes_de_aplicar'))
        next false
      end

      stage_title = account_label_title(result.stage) || raise("Etiqueta #{result.stage} não foi encontrada nesta conta.")
      kept = @conversation.label_list.to_a.reject { |label| Rotta::AutomaticLabels::CaioDecision::ARCHIVED_LABELS.include?(canonical(label)) }
      attributes = (@conversation.additional_attributes || {}).deep_dup
      attributes['rotta_archive_resume'] = result.to_attributes(@message)
      @conversation.additional_attributes = attributes
      @conversation.update_labels((kept + [stage_title]).uniq)
      @conversation.reload
      raise 'A confirmação autoritativa das etiquetas falhou.' unless @conversation.label_list.include?(stage_title)

      record(key, 'applied', nil, result.log_metadata.merge('labels' => @conversation.label_list))
      true
    end
  end

  # What the client wrote since they returned, for the assistant to answer:
  # this message, what came after it, and what came just before and nobody
  # answered. A voice note or a photo is already in the assistant's memory: it
  # is named.
  def archive_resume_text
    names = { 'audio' => 'um áudio', 'image' => 'uma imagem', 'video' => 'um vídeo', 'file' => 'um arquivo' }
    last_company = @conversation.messages.where(message_type: :outgoing, private: false).where.not(status: :failed)
                                .where('messages.created_at <= ?', @message.created_at).maximum(:created_at)
    since = [last_company, @message.created_at - ARCHIVE_SAME_TALK].compact.max
    @conversation.messages.where(message_type: :incoming, private: false)
                 .where('messages.created_at > ? OR messages.id >= ?', since, @message.id)
                 .reorder(:created_at, :id).limit(20).filter_map do |message|
      content = Rotta::AutomaticLabels::CaioRules.clean(message.content).strip
      content = '' if content.match?(Rotta::AutomaticLabels::CaioDecision::AUDIO_PLACEHOLDER)
      media = message.attachments.map { |attachment| names[attachment.file_type.to_s] }.compact.uniq
      next content.presence if media.empty?

      [content.presence, "[O cliente enviou #{media.join(' e ')}]"].compact.join(' ')
    end.join("\n").first(RottaAiStatus::ResumeClient::MAX_TEXT_CHARS)
  end

  # On the first company message after an archived client's photo or video.
  def schedule_archive_review
    return unless @conversation.rotta_archived?

    photo = @conversation.messages.where(message_type: :incoming, private: false)
                         .where('(messages.created_at, messages.id) < (?, ?)', @message.created_at, @message.id)
                         .where('messages.created_at > ?', Rotta::AutomaticLabels::CaioDecision::AUDIO_REPLY_WINDOW.ago)
                         .joins(:attachments).where(attachments: { file_type: %i[image video] })
                         .reorder(created_at: :desc, id: :desc).first
    return unless photo && @account.rotta_automatic_label_logs.exists?(event_key: "#{photo.id}:archive_reply", status: 'applied')
    return if @account.rotta_automatic_label_logs.exists?(event_key: "#{photo.id}:archive_review")

    Rotta::ArchiveReviewJob.set(wait: ARCHIVE_REVIEW_DELAY).perform_later(photo.id)
  end
end
