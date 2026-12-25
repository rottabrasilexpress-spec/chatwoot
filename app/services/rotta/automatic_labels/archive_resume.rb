# Decides whether a client who writes while archived goes back to the
# assistant instead of Caio Atenção.
#
# The trail the client was in when archived says where he goes back to:
# - contact trail (Primeiro, Segundo, Terceiro, Último contato) or KELVIN,
#   while the quote was still being made: back to Primeiro contato (or
#   KELVIN). A return, a greeting, data for the quote or a question resume
#   the assistant, which still has to collect the data and quote.
# - quote received: back to Orçamento feito, but only when the message shows
#   no evident intent yet ("bom dia", "oi", "tudo bem?"). The assistant
#   answers until the client says what he wants. Closing, a negotiation, a
#   specific question, a payment or asking for a person stay on the Caio
#   path, and so do a voice note and a document. A new or adjusted quote
#   goes back to the assistant, which quotes again.
# - closed: never resumes.
# Thanks, a refusal or an auto reply never resume.
# It only reads: the processor applies the result.
class Rotta::AutomaticLabels::ArchiveResume
  CONTACT_STAGES = %w[contato-instantaneo primeiro-contato segundo-contato terceiro-contato ultimo-contato].freeze
  QUOTE_STAGES = %w[orcamento-feito orcamento-tentativa-2 orcamento-tentativa-3 orcamento-tentativa-4 orcamento-5-dias
                    orcamento-10-dias orcamento-15-dias orcamento-instantaneo mudanca-futura emitir-contrato].freeze
  # Where each trail goes back to. Trails missing here (fechado) never resume.
  STAGE_FOR_TRAIL = { 'contato' => 'primeiro-contato', 'kelvin' => 'kelvin', 'orcamento' => 'orcamento-feito' }.freeze
  MIN_CONFIDENCE = 0.6
  CONTEXT_MESSAGES = 10
  LABEL_ADDED = /\b(?:added|adicionou)\s+(.+)\z/m
  # Without the AI, only a plain greeting counts as "no evident intent".
  GREETING = /\b(?:oi+e*|ola|opa|bom\s+dia|boa\s+(?:tarde|noite)|tudo\s+bem|td\s+bem|e\s+ai|eai)\b/

  Decision = Rotta::AutomaticLabels::CaioDecision
  Rules = Rotta::AutomaticLabels::CaioRules
  Classifier = Rotta::AutomaticLabels::HumanNeedClassifier

  Result = Struct.new(:resume, :reason, :stage, :trail, :source, :confidence, :detail, :archived, keyword_init: true) do
    def resume?
      resume == true
    end

    def log_metadata
      {
        'resume' => resume?,
        'reason' => reason,
        'stage' => stage,
        'trail' => trail,
        'source' => source,
        'confidence' => confidence,
        'detail' => detail.to_s.first(240).presence,
        'archived_conversation_id' => archived&.display_id
      }.compact
    end

    def to_attributes(message)
      {
        'message_id' => message.id,
        'stage' => stage,
        'trail' => trail,
        'source' => source,
        'confidence' => confidence,
        'reason' => detail.to_s.first(240).presence,
        'archived_at' => archived&.additional_attributes.to_h['rotta_archived_at'],
        'archived_conversation_id' => archived&.display_id,
        'resumed_at' => Time.current.iso8601
      }.compact
    end
  end

  def initialize(message, llm: true, classifier: nil)
    @message = message
    @conversation = message.conversation
    @llm = llm && Classifier.available?
    @classifier = classifier || Classifier.new
  end

  # nil when the client is not archived at all.
  def call
    return unless client_message?

    @archived = archived_conversation
    return unless @archived

    @trail = detect_trail
    return result(false, 'cliente_fechado') unless STAGE_FOR_TRAIL.key?(@trail)

    analysis = Rules.analyze(text)
    return result(false, 'resposta_automatica') if analysis.auto_reply
    return result(false, 'documento') if attachment_types.include?('file')

    # Before the contract, another day is a change to the quote.
    asked = analysis.categories(*caio_reaches)
    caio = (asked - ['remarcacao']).first
    return result(false, 'pedido_para_o_caio', detail: Rules::CATEGORIES[caio]) if caio
    return result(true, Decision::REVISION, detail: Rules::CATEGORIES['remarcacao']) if asked.any?
    # A new or adjusted quote: the assistant collects the changes and quotes again.
    return result(true, Decision::REVISION, detail: Rules::CATEGORIES['revisao_orcamento']) if analysis.revision?
    return quote_outcome(analysis) if quote_trail?

    # A voice note or a photo alone: the assistant reads it when it answers.
    return result(true, 'midia', detail: attachment_types.uniq.join(', ')) if analysis.empty? && attachment_types.any?

    @llm ? ask_llm(analysis) : by_rules(analysis)
  end

  private

  def quote_trail?
    @trail == 'orcamento'
  end

  # After a quote, a negotiation or an acceptance is an intent too.
  def caio_reaches
    quote_trail? ? [Rules::ANY, Rules::POST] : [Rules::ANY]
  end

  # A client who got the quote. Media may carry a decision nobody read yet
  # (voice notes are transcribed only on request): Caio looks at it.
  def quote_outcome(analysis)
    return result(false, 'midia_apos_orcamento', detail: attachment_types.uniq.join(', ')) if attachment_types.any?
    return result(false, 'sem_retomada') if analysis.decline || analysis.deferral

    @llm ? ask_llm(analysis) : by_rules(analysis)
  end

  def ask_llm(analysis)
    decision = @classifier.resume_decision(llm_context, trail: @trail)
    if decision.resume? && decision.confidence >= MIN_CONFIDENCE
      return result(true, 'ia_retomar', source: 'ia', confidence: decision.confidence, detail: decision.reason)
    end

    result(false, 'ia_nao_retomar', source: 'ia', confidence: decision.confidence, detail: decision.reason)
  rescue Classifier::Error => e
    by_rules(analysis, detail: "IA indisponível: #{e.message}")
  end

  # Without the AI. Before the quote: anything but thanks, a refusal or a
  # "vou pensar". After it: only a plain greeting.
  def by_rules(analysis, detail: nil)
    if quote_trail?
      greeting = analysis.greeting && analysis.text.match?(GREETING)
      return result(greeting, greeting ? 'regra_retomar' : 'sem_retomada', detail: detail)
    end
    return result(false, 'sem_retomada', detail: detail) if analysis.idle?

    result(true, 'regra_retomar', detail: detail)
  end

  # The conversation itself when archived, or the earlier archived
  # conversation of a contact who opened a new one.
  def archived_conversation
    return @conversation if labels_of(@conversation).intersect?(Decision::ARCHIVED_LABELS)
    return if @conversation.contact_id.blank?
    return if labels_of(@conversation).intersect?(QUOTE_STAGES + Decision::CLOSED_STAGES + ['caio-atencao'])
    return if prior_messages(@conversation).where(message_type: :incoming).count >= Decision::RECOVERY_WINDOW_INCOMING

    Conversation.where(account_id: @conversation.account_id, contact_id: @conversation.contact_id)
                .where.not(id: @conversation.id)
                .where('conversations.created_at < ?', @conversation.created_at)
                .where('conversations.cached_label_list ~* ?', Decision::ARCHIVED_PATTERN)
                .reorder(last_activity_at: :desc)
                .first
  end

  # contato, kelvin, orcamento or fechado: the stage the client was in when
  # archived. Messages win over labels: a quote with values means orcamento.
  def detect_trail
    return 'orcamento' if quote_sent?

    trail_of(previous_labels) || activity_trail || (pre_quote_sent? ? 'kelvin' : 'contato')
  end

  def trail_of(slugs)
    slugs = Array(slugs).map { |label| canonical(label) }
    return 'fechado' if slugs.intersect?(Decision::CLOSED_STAGES)
    return 'orcamento' if slugs.intersect?(QUOTE_STAGES)
    return 'kelvin' if slugs.include?('kelvin')

    'contato' if slugs.intersect?(CONTACT_STAGES)
  end

  # Saved by the conversation when it was archived (see Conversation).
  def previous_labels
    @archived.additional_attributes.to_h['rotta_archived_previous_labels']
  end

  # Conversations archived before the labels were saved: the last stage
  # label added before the archive, from the activity messages.
  def activity_trail
    scope = @archived.messages.where(message_type: :activity)
    scope = scope.where('messages.created_at <= ?', archived_at) if archived_at
    scope.reorder(created_at: :desc, id: :desc).limit(40).pluck(:content).each do |content|
      added = content.to_s[LABEL_ADDED, 1]
      next if added.blank?

      trail = trail_of(added.split(','))
      return trail if trail
    end
    nil
  end

  def archived_at
    value = @archived.additional_attributes.to_h['rotta_archived_at']
    value.present? ? Time.zone.parse(value.to_s) : nil
  rescue ArgumentError
    nil
  end

  def quote_sent?
    conversations_read.any? do |conversation|
      company = company_messages(conversation).where('left(messages.content, 150) !~* ?', Decision::PRE_QUOTE_HEADER)
      company.where('messages.content ~* ?', Decision::QUOTE_VALUE).where('messages.content ~* ?', Decision::QUOTE_WORDS).exists? ||
        company.where('messages.content ~* ?', Decision::QUOTE_MARKERS).exists?
    end
  end

  def pre_quote_sent?
    conversations_read.any? do |conversation|
      company_messages(conversation).where('left(messages.content, 150) ~* ?', Decision::PRE_QUOTE_HEADER).exists?
    end
  end

  def conversations_read
    [@archived, @conversation].uniq
  end

  def company_messages(conversation)
    prior_messages(conversation).where(message_type: :outgoing, private: false).where.not(status: :failed)
  end

  def prior_messages(conversation)
    conversation.messages.where('(messages.created_at, messages.id) < (?, ?)', @message.created_at, @message.id)
  end

  def llm_context
    recent = conversations_read.flat_map do |conversation|
      prior_messages(conversation).where(private: false, message_type: [:incoming, :outgoing]).where.not(status: :failed)
                                  .reorder(created_at: :desc, id: :desc).limit(CONTEXT_MESSAGES).to_a
    end
    recent = recent.sort_by { |message| [message.created_at, message.id] }.last(CONTEXT_MESSAGES)
    {
      last_message: describe(@message),
      recent_messages: recent.map do |message|
        { role: message.message_type == 'incoming' ? 'cliente' : 'empresa', content: describe(message) }
      end
    }
  end

  def describe(message)
    content = Rules.clean(message.content).gsub(/\s+/, ' ').strip
    content = '' if content.match?(Decision::AUDIO_PLACEHOLDER)
    types = message.attachments.map { |attachment| attachment.file_type.to_s }
    return content if types.empty?

    [content.presence, "[anexo: #{types.join(', ')}]"].compact.join(' ')
  end

  def text
    @text ||= begin
      content = @message.content.to_s
      content.match?(Decision::AUDIO_PLACEHOLDER) ? '' : content
    end
  end

  # A voice note whose file is not synced yet is still an audio.
  def attachment_types
    @attachment_types ||= begin
      types = @message.attachments.map { |attachment| attachment.file_type.to_s }
      types.empty? && @message.content.to_s.match?(Decision::AUDIO_PLACEHOLDER) ? ['audio'] : types
    end
  end

  def client_message?
    @message.message_type == 'incoming' && !@message.private? && [nil, 'text'].include?(@message.content_type)
  end

  def labels_of(conversation)
    conversation.label_list.map { |label| canonical(label) }
  end

  def canonical(value)
    I18n.transliterate(value.to_s).downcase.gsub(/[^a-z0-9]+/, '-').gsub(/^-|-$/, '').sub(/\A\d+-/, '')
  end

  def result(resume, reason, source: 'regra', confidence: nil, detail: nil)
    Result.new(resume: resume, reason: reason, stage: STAGE_FOR_TRAIL[@trail], trail: @trail, source: source,
               confidence: confidence, detail: detail, archived: @archived)
  end
end
