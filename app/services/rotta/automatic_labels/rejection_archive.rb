# Archives a client who refuses for good, after a warm farewell: the client
# closed with another company, no longer needs the move, gave up, has no
# interest or asked not to receive messages.
#
# Three gates, and a doubt at any of them keeps the conversation as it is:
#   1. RejectionRules: the message reads as a final refusal;
#   2. the conversation: nobody is serving the client, the client did not go on
#      writing, the company did not answer yet (see #blocked_reason);
#   3. the AI reads the conversation and confirms the refusal with a high
#      confidence.
# Runs DELAY after the message (RejectionArchiveJob), so a client who sends
# several messages in a row is read as a whole. Archiving pauses the assistant
# in n8n and drops the reply it was preparing ("Pausar IA ao arquivar").
# Caio Atenção and closed clients are never touched: a person decides those.
class Rotta::AutomaticLabels::RejectionArchive
  DELAY = 25.seconds
  MIN_CONFIDENCE = 0.9
  # A person wrote to the client recently: the person decides.
  RECENT_HUMAN_WINDOW = 2.hours
  BLOCKING_LABELS = %w[caio-atencao clientes-fechados finalizados emitir-contrato].freeze
  ARCHIVED_LABELS = %w[arquivado arquivados].freeze
  KEY = 'rejection_archive'.freeze

  Rules = Rotta::AutomaticLabels::CaioRules
  Gate = Rotta::AutomaticLabels::RejectionRules
  Classifier = Rotta::AutomaticLabels::HumanNeedClassifier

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
  # decide whether to schedule the job.
  def self.candidate?(message)
    return false unless message.message_type == 'incoming' && !message.private?
    return false if message.conversation.nil? || message.conversation.rotta_archived?

    Gate.call(message.content).candidate?
  end

  def call
    return unless @conversation && @account
    return if @account.rotta_automatic_label_logs.exists?(event_key: event_key)

    gate = Gate.call(@message.content)
    return skip('sem_recusa', 'bloqueio' => gate.pattern) unless gate.candidate?

    reason = blocked_reason
    return skip(reason, 'tipo' => gate.kind) if reason
    return skip('ia_indisponivel', 'tipo' => gate.kind) unless Classifier.available?

    decision = @classifier.rejection_decision(llm_context(gate))
    metadata = { 'tipo' => decision.kind, 'regra' => gate.kind, 'confianca' => decision.confidence, 'motivo' => decision.reason }
    return skip('ia_nao_confirmou', metadata) unless decision.rejection? && decision.confidence >= MIN_CONFIDENCE

    apply(decision, metadata)
  rescue Classifier::Error => e
    skip('ia_indisponivel', 'erro' => e.message.first(240))
  end

  private

  # nil when the conversation may be archived.
  def blocked_reason
    @conversation.reload
    return 'nao_e_texto_do_cliente' unless client_text?
    return 'com_anexo' if @message.attachments.any?
    return 'ja_arquivado' if @conversation.rotta_archived?
    return 'etiqueta_de_atendimento' if canonical_labels(@conversation).intersect?(BLOCKING_LABELS)
    return 'canal_nao_suportado' unless @conversation.inbox&.channel_type == 'Channel::Api'
    return 'sem_whatsapp_individual' unless RottaAiStatus::RemoteJid.for(@conversation).to_s.end_with?('@s.whatsapp.net')
    return 'sem_conversa_anterior' unless prior_messages.where(message_type: :outgoing, private: false).exists?
    return 'ja_respondido' if later_messages.where(message_type: :outgoing, private: false).where.not(status: :failed).exists?
    return 'cliente_continuou' unless later_client_messages_idle?
    return 'atendimento_humano' if recent_human_reply?
    return 'outra_conversa_em_atendimento' if other_conversation_in_service?

    nil
  end

  def client_text?
    @message.message_type == 'incoming' && !@message.private? && [nil, 'text'].include?(@message.content_type)
  end

  # What the client wrote after the refusal must be a thanks, a goodbye or
  # nothing new: anything else is still a conversation.
  def later_client_messages_idle?
    later_messages.where(message_type: :incoming, private: false).limit(10).all? do |message|
      message.attachments.none? && Rules.analyze(message.content).idle?
    end
  end

  # The assistant also writes as a user: a person is a message typed in
  # Chatwoot ("chatwoot-human") or sent from the phone, not through the API.
  def recent_human_reply?
    @conversation.messages.where(message_type: :outgoing, private: false)
                 .where('messages.created_at > ?', RECENT_HUMAN_WINDOW.ago)
                 .reorder(created_at: :desc).limit(50).any? do |message|
      attributes = message.content_attributes.to_h
      attributes['uazapi_track_source'] == 'chatwoot-human' || attributes['uazapi_was_sent_by_api'] == false
    end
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

      farewell = @conversation.messages.create!(
        account_id: @account.id, inbox_id: @conversation.inbox_id, message_type: :outgoing, content_type: :text,
        private: false, content: self.class.farewell_for(decision.kind),
        additional_attributes: { 'rotta_rejection_farewell' => true }
      )
      attributes = (@conversation.additional_attributes || {}).deep_dup
      attributes['rotta_rejection_archive'] = metadata.merge(
        'message_id' => @message.id, 'farewell_message_id' => farewell.id, 'archived_at' => Time.current.iso8601
      )
      @conversation.additional_attributes = attributes
      @conversation.update_labels([archived_title])
      @conversation.reload
      raise 'A confirmação autoritativa das etiquetas falhou.' unless @conversation.rotta_archived?

      record('applied', metadata.merge('farewell_message_id' => farewell.id, 'labels' => @conversation.label_list))
    end
  end

  def llm_context(gate)
    recent = prior_messages.where(private: false, message_type: [:incoming, :outgoing]).where.not(status: :failed)
                           .reorder(created_at: :desc, id: :desc).limit(Classifier::MAX_CONTEXT_MESSAGES).to_a.reverse
    {
      phase: canonical_labels(@conversation).join(', ').presence || 'sem etiqueta',
      hint: Gate::KINDS[gate.kind],
      last_message: Rules.clean(@message.content).gsub(/\s+/, ' ').strip,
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
    "#{@message.id}:#{KEY}"
  end

  def skip(reason, metadata = {})
    record('skipped', metadata.merge('reason' => reason))
    nil
  end

  def record(status, metadata)
    RottaAutomaticLabelLog.create_with(
      account: @account, conversation: @conversation, message: @message,
      automation_key: KEY, status: status, metadata: metadata
    ).find_or_create_by!(account: @account, event_key: event_key)
  rescue ActiveRecord::RecordNotUnique
    nil
  end
end
