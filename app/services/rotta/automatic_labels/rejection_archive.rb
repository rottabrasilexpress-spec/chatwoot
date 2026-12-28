# Archives a client who refuses for good, after a warm farewell: the client
# closed with another company, no longer needs the move, gave up, has no
# interest or asked not to receive messages.
#
# Three gates, and a doubt at any of them keeps the conversation as it is:
#   1. RejectionRules: the message reads as a final refusal, or has a word that
#      may be one (the AI understands it, the word only calls the AI). A voice
#      note is transcribed and always goes to the AI;
#   2. the conversation: the client did not go on writing (see #blocked_reason).
#      When a person is serving the client, PERSON_WAIT gives them time to
#      answer, and the AI also reads what they wrote;
#   3. the AI reads the conversation and confirms the refusal with a high
#      confidence.
# Runs DELAY after the message (RejectionArchiveJob), so a client who sends
# several messages in a row is read as a whole. Archiving pauses the assistant
# in n8n and drops the reply it was preparing ("Pausar IA ao arquivar"). When
# the assistant answered the refusal first, its answer is the goodbye: the
# conversation is archived without a second one. It works the same with the
# assistant on or off.
# When the message may or may not be a goodbye and nobody answers it, the client
# is asked once whether they still want the move.
# Closed clients are never touched: a person decides those. A client in Caio
# Atenção who gives up is archived too (every label goes).
class Rotta::AutomaticLabels::RejectionArchive
  DELAY = 25.seconds
  MIN_CONFIDENCE = 0.9
  # A person wrote to the client recently: they get PERSON_WAIT to answer the
  # refusal (a better offer keeps the client), then the AI reads it all.
  RECENT_HUMAN_WINDOW = 2.hours
  PERSON_WAIT = 15.minutes
  # The assistant answers within a couple of minutes: only then the question.
  QUESTION_WAIT = 4.minutes
  QUESTION_EVERY = 30.days
  QUESTION_KEY = 'rotta_rejection_question'.freeze
  QUESTION = 'Só pra eu me organizar por aqui: você ainda quer seguir com a mudança com a gente ou posso encerrar o seu atendimento?'.freeze
  # The file of a voice note is synced after the message: the job looks again
  # every AUDIO_RETRY until the message is AUDIO_WAIT old.
  AUDIO_RETRY = 30.seconds
  AUDIO_WAIT = 3.minutes
  # The AI (or the transcription) was down: the refusal is read again every
  # AI_RETRY until the message is AI_RETRY_FOR old, then the failure is logged.
  AI_RETRY = 10.minutes
  AI_RETRY_FOR = 6.hours
  AUDIO_NOTE = '[Áudio do cliente, transcrito]'.freeze
  BLOCKING_LABELS = %w[clientes-fechados finalizados emitir-contrato].freeze
  ARCHIVED_LABELS = %w[arquivado arquivados].freeze
  KEY = 'rejection_archive'.freeze
  # A refusal in pieces: the AI reads up to this many client messages together.
  BURST_MESSAGES = 8
  REFUSED_ANYWAY = %w[refused plain_refusal].freeze
  # Company messages read back for a discount or a final value.
  FINAL_OFFER_LOOKBACK = 6

  Rules = Rotta::AutomaticLabels::CaioRules
  Gate = Rotta::AutomaticLabels::RejectionRules
  Classifier = Rotta::AutomaticLabels::HumanNeedClassifier
  Postponed = Rotta::AutomaticLabels::Postponed

  CLOSING = "Para não ficar te incomodando, vamos tirar você das nossas mensagens por aqui. Se algum dia precisar " \
            "de mudança ou frete, é só mandar um oi que a gente atende com todo carinho.\n\n" \
            'Um grande abraço e tudo de bom! 🙏'.freeze
  FAREWELLS = {
    'fechou_com_outra' => "Que bom que você já conseguiu resolver a sua mudança! 😊 Muito obrigado pela atenção e " \
                          "pela oportunidade de fazer o seu orçamento.\n\n" \
                          "Para não ficar te incomodando, vamos tirar você das nossas mensagens por aqui. Se algum dia " \
                          "precisar de mudança ou frete, é só mandar um oi que a gente atende com todo carinho.\n\n" \
                          'Desejamos tudo de bom na nova casa! 🏡✨',
    'preco' => "Entendemos, e agradecemos muito a sinceridade! 😊 Obrigado pela atenção e pela oportunidade de fazer " \
               "o seu orçamento.\n\n#{CLOSING}",
    'pediu_para_parar' => "Tudo bem, pedido anotado! 🙏 Vamos tirar você das nossas mensagens agora mesmo e não vamos " \
                          "mais incomodar. Muito obrigado pela atenção.\n\n" \
                          'Se algum dia precisar de mudança ou frete, é só mandar um oi. Um grande abraço!'
  }.freeze
  DEFAULT_FAREWELL = "Tudo bem, entendemos perfeitamente! 😊 Muito obrigado pela atenção e pela oportunidade de " \
                     "fazer o seu orçamento.\n\n#{CLOSING}".freeze

  def self.farewell_for(kind)
    FAREWELLS.fetch(kind.to_s, DEFAULT_FAREWELL)
  end

  def initialize(message, classifier: nil)
    @message = message
    @conversation = message.conversation
    @account = message.account
    @classifier = classifier || Classifier.new
  end

  # Whether the message may be a final refusal: cheap, for the Processor to
  # decide whether to schedule the job. Every voice note is: only its
  # transcription tells.
  def self.candidate?(message)
    return false unless message.message_type == 'incoming' && !message.private?
    return false if message.conversation.nil? || message.conversation.rotta_archived?
    return true if audio?(message)
    return true if Gate.call(message.content).candidate?

    burst = burst_for(message)
    Gate.possible?(burst) || (burst.match?(/\p{L}/) && asked_before?(message)) ||
      Postponed.gate?(burst, waiting: Postponed.waiting?(message.conversation))
  end

  # The client's messages since the company last wrote, this one included: a
  # refusal often comes in pieces ("Obrigada. Mas por esse valor não dá" /
  # "Não mais" / "Mesmo assim obrigada pela atenção").
  def self.burst_for(message)
    before = message.conversation.messages.where('(messages.created_at, messages.id) < (?, ?)', message.created_at, message.id)
    last_company = last_company_message(message)
    scope = before.where(message_type: :incoming, private: false)
    scope = scope.where('(messages.created_at, messages.id) > (?, ?)', last_company.created_at, last_company.id) if last_company
    texts = scope.reorder(created_at: :desc, id: :desc).limit(BURST_MESSAGES - 1).to_a.reverse.map(&:content) + [message.content]
    texts.map { |content| Rules.clean(content).gsub(/\s+/, ' ').strip }.reject(&:blank?).join(' / ')
  end

  # The same, for a company message: what the client had written when it was sent.
  def self.burst_before(message)
    last = message.conversation.messages.where('(messages.created_at, messages.id) < (?, ?)', message.created_at, message.id)
                  .where(message_type: :incoming, private: false).reorder(created_at: :desc, id: :desc).first
    last ? burst_for(last) : ''
  end

  def self.last_company_message(message)
    message.conversation.messages.where('(messages.created_at, messages.id) < (?, ?)', message.created_at, message.id)
           .where(message_type: :outgoing, private: false).where.not(status: :failed)
           .reorder(created_at: :desc, id: :desc).first
  end

  # The client is answering the question about still wanting the move.
  def self.asked_before?(message)
    last_company_message(message)&.additional_attributes.to_h[QUESTION_KEY] == true
  end

  # Its file, or the placeholder that comes before the file is synced.
  def self.audio?(message)
    message.attachments.any? { |attachment| attachment.file_type.to_s == 'audio' } ||
      message.content.to_s.match?(Rotta::AutomaticLabels::CaioDecision::AUDIO_PLACEHOLDER)
  end

  def call
    return unless @conversation && @account
    return if @account.rotta_automatic_label_logs.exists?(event_key: event_key)
    return audio_call if self.class.audio?(@message)

    gate = Gate.call(@message.content)
    return skip('sem_recusa', 'bloqueio' => gate.pattern) unless self.class.candidate?(@message)

    reason = blocked_reason
    return skip(reason, { 'tipo' => gate.kind }.compact) if reason
    return look_later(PERSON_WAIT) if wait_for_person?

    decide(gate.kind, self.class.burst_for(@message), { 'bloqueio' => gate.pattern }.compact)
  rescue Classifier::Error => e
    try_again_or_skip('ia_indisponivel', 'erro' => e.message.first(240))
  end

  def self.human?(message)
    attributes = message.content_attributes.to_h
    attributes['uazapi_track_source'] == 'chatwoot-human' || attributes['uazapi_was_sent_by_api'] == false
  end

  # What the client said in a voice note; nil while its file is not synced.
  def spoken_text
    audio_file && transcript
  end

  # How the negotiation stands before the message, for the AI: whether the
  # company already answered it with a discount or a final value. nil when
  # none of its last messages did.
  def self.negotiation_note(message)
    conversation = message.conversation
    return nil unless conversation

    offer = conversation.messages.where(message_type: :outgoing, private: false).where.not(status: :failed)
                        .where('(messages.created_at, messages.id) < (?, ?)', message.created_at, message.id)
                        .reorder(created_at: :desc, id: :desc).limit(FINAL_OFFER_LOOKBACK).to_a
                        .find { |item| Gate.final_offer?(item.content) }
    return nil unless offer

    "A empresa já respondeu à negociação com um desconto ou um valor final: \"#{Rules.clean(offer.content).gsub(/\s+/, ' ').strip.first(220)}\". " \
      'Não há mais margem de reajuste: se o cliente recusa esse valor, a negociação acabou.'
  end

  private

  # Runs again WAIT after the message and logs nothing, so that run decides.
  def look_later(wait)
    Rotta::RejectionArchiveJob.set(wait_until: @message.created_at + wait).perform_later(@message.id)
    nil
  end

  # Logs nothing while it can still try: a log would close the message for good.
  def try_again_or_skip(reason, metadata)
    return skip(reason, metadata) if @message.created_at < AI_RETRY_FOR.ago

    Rotta::RejectionArchiveJob.set(wait: AI_RETRY).perform_later(@message.id)
    nil
  end

  def wait_for_person?
    @message.created_at > PERSON_WAIT.ago && recent_human_reply?
  end

  # The client was unclear and nobody answered: asks once, never over a person.
  def ask_in_doubt(metadata)
    return skip('duvida_ja_respondida', metadata) if later_company_messages.any? || recent_human_reply? || asked_recently?
    return look_later(QUESTION_WAIT) if @message.created_at > QUESTION_WAIT.ago

    @conversation.with_lock do
      next skip('duvida_ja_respondida', metadata) if blocked_reason || later_company_messages.any?

      question = send_message(QUESTION, QUESTION_KEY)
      skip('duvida_perguntou', metadata.merge('pergunta_message_id' => question.id))
    end
  end

  def asked_recently?
    @conversation.messages.where(message_type: :outgoing).where('messages.created_at > ?', QUESTION_EVERY.ago)
                 .reorder(id: :desc).limit(200).any? { |message| message.additional_attributes.to_h[QUESTION_KEY] == true }
  end

  # A voice note is read through its transcription, always by the AI: the
  # rules only give it a hint.
  def audio_call
    reason = blocked_reason
    return skip(reason, 'midia' => 'audio') if reason
    return wait_for_audio unless audio_file
    return look_later(PERSON_WAIT) if wait_for_person?

    spoken = transcript
    metadata = { 'midia' => 'audio', 'transcricao' => spoken.first(240) }
    return skip('audio_sem_fala', metadata) unless spoken.match?(/\p{L}/)

    gate = Gate.call(spoken)
    decide(gate.kind, "#{AUDIO_NOTE} #{spoken}", metadata.merge('bloqueio' => gate.pattern).compact)
  rescue Rotta::OpenRouterTranscriber::Error => e
    try_again_or_skip('transcricao_falhou', 'midia' => 'audio', 'erro' => e.message.first(240))
  rescue ActiveStorage::FileNotFoundError => e
    skip('transcricao_falhou', 'midia' => 'audio', 'erro' => e.message.first(240))
  end

  # Not synced yet: looks again later and logs nothing, so the retry decides.
  def wait_for_audio
    return skip('audio_sem_arquivo', 'midia' => 'audio') if @message.created_at < AUDIO_WAIT.ago

    Rotta::RejectionArchiveJob.set(wait: AUDIO_RETRY).perform_later(@message.id)
    nil
  end

  def audio_file
    @audio_file ||= @message.attachments.find { |attachment| attachment.file_type.to_s == 'audio' && attachment.file.attached? }
  end

  # One already saved on the attachment is reused. A UAZAPI voice note may come
  # without an extension, which tells the provider the format: the content type does.
  def transcript
    saved = audio_file.meta.to_h['transcribed_text'].to_s
    return saved.gsub(/\s+/, ' ').strip if saved.present?

    blob = audio_file.file.blob
    raise Rotta::OpenRouterTranscriber::Error, 'Áudio grande demais' if blob.byte_size.to_i > Rotta::OpenRouterTranscriber::BYTE_LIMIT

    filename = blob.filename.to_s
    if blob.filename.extension_without_delimiter.blank?
      filename = "#{filename}.#{blob.content_type.to_s.downcase.split(';').first.to_s.split('/').last.presence || 'ogg'}"
    end
    blob.open { |file| Rotta::OpenRouterTranscriber.new.transcribe(file: file, filename: filename) }.to_s.gsub(/\s+/, ' ').strip
  end

  # rule_kind: what the rules read in the message, nil when they read nothing.
  def decide(rule_kind, last_message, extra = {})
    return skip('ia_indisponivel', extra.merge('tipo' => rule_kind).compact) unless Classifier.available?

    context = llm_context(rule_kind, last_message)
    decision = @classifier.rejection_decision(context)
    metadata = extra.merge('tipo' => decision.kind, 'regra' => rule_kind, 'confianca' => decision.confidence,
                           'motivo' => decision.reason).compact
    refused = decision.rejection? && decision.confidence >= MIN_CONFIDENCE
    return price_to_kelvin(metadata) if refused && only_the_price?(decision, context, extra['bloqueio'])

    # "Não vou poder me mudar tão cedo" reads as a refusal too: later is not never.
    later = Postponed.new(@message, classifier: @classifier).call(last_message, context, refused: refused)
    return skip('adiou', metadata.merge('adiamento' => later)) if later
    return apply(decision, metadata) if refused
    return ask_in_doubt(metadata) if decision.doubt?

    skip('ia_nao_confirmou', metadata)
  end

  # Only complained about the value, and nobody answered it yet: Kelvin decides
  # the value before anything is archived ("muito caro, não vou querer" is a
  # refusal all the same).
  def only_the_price?(decision, context, pattern)
    decision.kind == 'preco' && context[:negotiation].nil? && REFUSED_ANYWAY.exclude?(pattern)
  end

  def price_to_kelvin(metadata)
    Rotta::PriceSilenceJob.set(wait: Rotta::AutomaticLabels::PriceSilence::WAIT).perform_later(@message.id)
    skip('preco_vai_para_a_calculadora', metadata)
  end

  # nil when the conversation may be archived.
  def blocked_reason
    @conversation.reload
    return 'nao_e_texto_do_cliente' unless client_text?
    return 'com_anexo' if @message.attachments.any? { |attachment| attachment.file_type.to_s != 'audio' }
    return 'ja_arquivado' if @conversation.rotta_archived?
    return 'etiqueta_de_atendimento' if canonical_labels(@conversation).intersect?(BLOCKING_LABELS)
    return 'canal_nao_suportado' unless @conversation.inbox&.channel_type == 'Channel::Api'
    return 'sem_whatsapp_individual' unless RottaAiStatus::RemoteJid.for(@conversation).to_s.end_with?('@s.whatsapp.net')
    return 'sem_conversa_anterior' unless prior_messages.where(message_type: :outgoing, private: false).exists?
    return 'cliente_continuou' unless later_client_messages_idle?
    return 'outra_conversa_em_atendimento' if other_conversation_in_service?

    nil
  end

  def later_company_messages
    later_messages.where(message_type: :outgoing, private: false).where.not(status: :failed).reorder(:created_at, :id).to_a
  end

  def client_text?
    @message.message_type == 'incoming' && !@message.private? && [nil, 'text'].include?(@message.content_type)
  end

  # What the client wrote after the refusal must be a thanks, a goodbye, a
  # reaction or nothing new: anything else is still a conversation.
  def later_client_messages_idle?
    later_messages.where(message_type: :incoming, private: false).limit(10).all? do |message|
      analysis = Rules.analyze(message.content)
      sticker?(message) || (message.attachments.none? && (analysis.auto_reply || analysis.idle?))
    end
  end

  def sticker?(message)
    message.content.to_s.match?(/\A\[sticker(?:message)?\]\z/i) ||
      (message.content.blank? && message.attachments.any? &&
        message.attachments.all? { |attachment| attachment.file.attached? && attachment.file.content_type == 'image/webp' })
  end

  # The assistant also writes as a user: a person is a message typed in
  # Chatwoot ("chatwoot-human") or sent from the phone, not through the API.
  def recent_human_reply?
    @conversation.messages.where(message_type: :outgoing, private: false)
                 .where('messages.created_at > ?', RECENT_HUMAN_WINDOW.ago)
                 .reorder(created_at: :desc).limit(50).any? { |message| human?(message) }
  end

  def human?(message)
    self.class.human?(message)
  end

  # Archiving resolves the contact's other conversations too.
  def other_conversation_in_service?
    return false if @conversation.contact_id.blank?

    Conversation.where(account_id: @conversation.account_id, contact_id: @conversation.contact_id)
                .where.not(id: @conversation.id)
                .where.not(status: Conversation.statuses[:resolved])
                .any? { |conversation| canonical_labels(conversation).intersect?(BLOCKING_LABELS) }
  end

  def apply(decision, metadata)
    @conversation.with_lock do
      reason = blocked_reason
      next skip("mudou_antes_de_aplicar:#{reason}", metadata) if reason

      archived_title = ARCHIVED_LABELS.lazy.filter_map { |slug| account_label_title(slug) }.first
      raise 'Etiqueta arquivado não foi encontrada nesta conta.' unless archived_title

      # The assistant already answered the refusal: its answer is the goodbye.
      answered = later_company_messages.any?
      farewell = answered ? nil : send_farewell(decision.kind)
      details = metadata.merge('farewell_message_id' => farewell&.id, 'despedida' => answered ? 'resposta_da_assistente' : 'enviada')
      attributes = (@conversation.additional_attributes || {}).deep_dup
      attributes['rotta_rejection_archive'] = details.except('transcricao').merge(
        'message_id' => @message.id, 'archived_at' => Time.current.iso8601
      ).compact
      @conversation.additional_attributes = attributes
      @conversation.update_labels([archived_title])
      @conversation.reload
      raise 'A confirmação autoritativa das etiquetas falhou.' unless @conversation.rotta_archived?

      record('applied', details.merge('labels' => @conversation.label_list).compact)
    end
  end

  def send_farewell(kind)
    send_message(self.class.farewell_for(kind), 'rotta_rejection_farewell')
  end

  def send_message(content, mark)
    @conversation.messages.create!(
      account_id: @account.id, inbox_id: @conversation.inbox_id, message_type: :outgoing, content_type: :text,
      private: false, content: content, additional_attributes: { mark => true }
    )
  end

  def llm_context(rule_kind, last_message)
    recent = prior_messages.where(private: false, message_type: [:incoming, :outgoing]).where.not(status: :failed)
                           .reorder(created_at: :desc, id: :desc).limit(Classifier::MAX_CONTEXT_MESSAGES).to_a.reverse
    {
      phase: canonical_labels(@conversation).join(', ').presence || 'sem etiqueta',
      hint: rule_kind && Gate::KINDS[rule_kind],
      negotiation: self.class.negotiation_note(@message),
      last_message: last_message,
      later_messages: later_company_messages.last(3).map { |message| "empresa: #{describe(message)}" },
      recent_messages: recent.map do |message|
        { role: message.message_type == 'incoming' ? 'cliente' : 'empresa', content: describe(message) }
      end
    }
  end

  def describe(message)
    content = Rules.clean(message.content).gsub(/\s+/, ' ').strip
    types = message.attachments.map { |attachment| attachment.file_type.to_s }
    return content if types.empty?

    [content.presence, "[anexo: #{types.join(', ')}]"].compact.join(' ')
  end

  def prior_messages
    @conversation.messages.where('(messages.created_at, messages.id) < (?, ?)', @message.created_at, @message.id)
  end

  def later_messages
    @conversation.messages.where('(messages.created_at, messages.id) > (?, ?)', @message.created_at, @message.id)
  end

  def account_label_title(slug)
    @account.labels.find { |label| canonical(label.title) == slug }&.title
  end

  def canonical_labels(conversation)
    conversation.label_list.map { |label| canonical(label) }
  end

  def canonical(value)
    I18n.transliterate(value.to_s).downcase.gsub(/[^a-z0-9]+/, '-').gsub(/^-|-$/, '').sub(/\A\d+-/, '')
  end

  def event_key
    "#{@message.id}:#{self.class::KEY}"
  end

  def skip(reason, metadata = {})
    record('skipped', metadata.merge('reason' => reason))
    nil
  end

  def record(status, metadata)
    RottaAutomaticLabelLog.create_with(
      account: @account, conversation: @conversation, message: @message,
      automation_key: self.class::KEY, status: status, metadata: metadata
    ).find_or_create_by!(account: @account, event_key: event_key)
  rescue ActiveRecord::RecordNotUnique
    nil
  end
end
