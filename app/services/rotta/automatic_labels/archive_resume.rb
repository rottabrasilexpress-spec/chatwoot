# Decides what to do with a client who writes while archived. The assistant
# answers him inside the archive, and the label only comes off when he really
# goes back to his move:
#
# - leave: he entered a trail again (asks for the quote, sends data, asks about
#   or adjusts the quote he got). Back to Primeiro contato, or to Orçamento
#   feito when he already had the values. KELVIN is never put here: it comes
#   with the pre-quote, like for everybody.
# - caio: he already had the quote, and the rules every client goes through say
#   he needs Caio (closing, a document, a payment, a negotiation...). Before
#   the quote Caio never comes in, like for everybody.
# - reply: a greeting, "ainda não sei", a general question, a photo: the
#   assistant answers and the conversation stays archived.
# - quiet: thanks, a goodbye, another refusal or an auto reply.
# - listen: a voice note, judged once it is transcribed.
# - people: a client who had closed stays with the people (see CaioDecision).
# It only reads: the processor applies the result.
class Rotta::AutomaticLabels::ArchiveResume
  CONTACT_STAGES = %w[contato-instantaneo primeiro-contato segundo-contato terceiro-contato ultimo-contato].freeze
  QUOTE_STAGES = %w[orcamento-feito orcamento-tentativa-2 orcamento-tentativa-3 orcamento-tentativa-4 orcamento-5-dias
                    orcamento-10-dias orcamento-15-dias orcamento-instantaneo mudanca-futura emitir-contrato].freeze
  # Where each trail goes back to. Trails missing here (fechado) never resume.
  STAGE_FOR_TRAIL = { 'contato' => 'primeiro-contato', 'kelvin' => 'primeiro-contato', 'orcamento' => 'orcamento-feito' }.freeze
  MIN_CONFIDENCE = 0.6
  CONTEXT_MESSAGES = 10
  LABEL_ADDED = /\b(?:added|adicionou)\s+(.+)\z/m
  # Reasons that do not call Caio yet: at most they bring the client back to
  # his quote. The assistant goes on, and from the next message on he is a
  # client in Orçamento feito like the others.
  NOT_FOR_CAIO_YET = %w[interesse duvida_comercial remarcacao retorno_arquivado ia].freeze
  # Words of someone going ahead also come in a refusal ("não cabe no meu
  # orçamento, recebi outra proposta"): the AI reads the message before the
  # client leaves the archive for Caio.
  GOING_AHEAD = %w[negociacao quer_fechar quer_fechar_com_empecilho aceite pagamento contrato].freeze
  # A greeting alone reads as a thanks for the rules ("bom dia", "boa tarde").
  GREETING = /\b(?:oi+e*|ola|opa|bom\s+dia|boa\s+(?:tarde|noite)|tudo\s+bem|td\s+bem|e\s+ai|eai)\b/
  # What the AI answers, as an action.
  ACTIONS = { 'trilha' => :leave, 'responder' => :reply, 'silencio' => :quiet }.freeze

  Decision = Rotta::AutomaticLabels::CaioDecision
  Rules = Rotta::AutomaticLabels::CaioRules
  Classifier = Rotta::AutomaticLabels::HumanNeedClassifier

  Result = Struct.new(:action, :reason, :stage, :trail, :source, :confidence, :detail, :archived, :caio, keyword_init: true) do
    def log_metadata
      {
        'action' => action.to_s,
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

  # spoken: what a voice note says, once transcribed ('' when it could not be).
  def initialize(message, llm: true, classifier: nil, spoken: nil)
    @message = message
    @conversation = message.conversation
    @llm = llm && Classifier.available?
    @classifier = classifier || Classifier.new
    @spoken = spoken
  end

  # nil when the client is not archived at all.
  def call
    return unless client_message?

    @archived = archived_conversation
    return unless @archived

    @trail = detect_trail
    return result(:people, 'cliente_fechado') unless STAGE_FOR_TRAIL.key?(@trail)
    return result(:listen, 'audio') if voice_note? && @spoken.nil?

    @analysis = Rules.analyze(text)
    return result(:quiet, 'resposta_automatica') if @analysis.auto_reply
    return result(:quiet, 'sem_texto_do_cliente') if nothing_said?

    after_quote || back_to_the_quote || quiet_by_rule || ask
  end

  # A photo alone says nothing: how the assistant answered it tells whether
  # the client is sending what he will move. nil when he stays archived.
  def after_reply(reply)
    return unless client_message? && @llm && reply.present?

    @archived = archived_conversation
    @trail = detect_trail if @archived
    return unless STAGE_FOR_TRAIL.key?(@trail)

    decision = @classifier.archived_decision(llm_context.merge(assistant_reply: reply))
    return unless ACTIONS[decision.action] == :leave && decision.confidence >= MIN_CONFIDENCE

    result(:leave, 'ia_pela_resposta', source: 'ia', confidence: decision.confidence, detail: decision.reason)
  rescue Classifier::Error
    nil
  end

  private

  # "Mensagem deletada", a pinned message, a call, a shared contact, a sticker.
  def nothing_said?
    return true if @message.content.to_s.match?(Rules::STICKER)

    attachment_types.empty? && @analysis.text.match?(Decision::NOT_WRITTEN)
  end

  def quote_trail?
    @trail == 'orcamento'
  end

  # The same decision a client in Orçamento feito goes through. Before the
  # quote the client is the assistant's.
  def after_quote
    return unless quote_trail?

    outcome = Decision.new(@message, llm: @llm, classifier: @classifier, labels: [STAGE_FOR_TRAIL[@trail]], text: @spoken).call
    return unless outcome.apply?

    going_ahead = GOING_AHEAD.include?(outcome.category)
    # "Gostaria de retomar o contato": only the AI reads a closing there.
    return if NOT_FOR_CAIO_YET.include?(outcome.category) || (going_ahead && outcome.source == 'ia')

    stays = still_archived(going_ahead ? %i[reply quiet] : %i[quiet])
    return stays if stays

    outcome.recovered = true
    outcome.archived_at = @archived.additional_attributes.to_h['rotta_archived_at']
    outcome.archived_conversation_id = @archived.display_id
    result(:caio, outcome.category, caio: outcome, source: outcome.source, confidence: outcome.confidence, detail: outcome.reason)
  end

  # What the AI answers when it does not see the client coming back. A
  # complaint only stays when he also refuses ("já contratei outra porque vocês
  # demoraram"). nil when Caio is right, or when the AI is down.
  def still_archived(actions)
    return if !@llm || (attachment_types - ['audio']).any?

    answer = ask
    answer if answer.source == 'ia' && actions.include?(answer.action)
  end

  # Another day, a new quote or an adjusted one: the assistant collects the
  # changes and quotes again.
  def back_to_the_quote
    asked = %w[remarcacao revisao_orcamento].find { |category| @analysis.categories.include?(category) }
    return result(:leave, Decision::REVISION, detail: Rules::CATEGORIES[asked]) if asked

    # Before the quote a file is the list of what goes.
    result(:leave, 'documento') if !quote_trail? && attachment_types.include?('file')
  end

  # "Sim" and "ok" may answer a question of ours, and "bom dia" or "?" wants an
  # answer: then the AI reads them.
  def quiet_by_rule
    return if (attachment_types - ['audio']).any? || !@analysis.idle?
    return if @analysis.text.match?(GREETING) || @analysis.text.include?('?')
    # A voice note nobody could transcribe: the assistant hears it.
    return if voice_note? && @analysis.empty?

    result(:quiet, 'sem_retomada') unless company_asked?
  end

  def ask
    return by_rules unless @llm

    decision = @classifier.archived_decision(llm_context)
    action = ACTIONS.fetch(decision.action)
    # A doubt never takes the label off, and never leaves the client unanswered.
    action = :reply if decision.confidence < MIN_CONFIDENCE
    result(action, "ia_#{decision.action}", source: 'ia', confidence: decision.confidence, detail: decision.reason)
  rescue Classifier::Error => e
    by_rules("IA indisponível: #{e.message}")
  end

  # Without the AI the label stays: the assistant answers and, if nobody does,
  # the client goes back to his trail (Processor#check_unanswered).
  def by_rules(detail = nil)
    quiet = @analysis.text.match?(Rotta::AutomaticLabels::RejectionRules::STOP) ||
            (@analysis.idle? && !@analysis.text.match?(GREETING))
    result(quiet ? :quiet : :reply, quiet ? 'sem_retomada' : 'regra_responder', detail: detail)
  end

  def company_asked?
    last = company_messages(@conversation).reorder(created_at: :desc, id: :desc).pick(:content)
    Rules.clean(last).include?('?')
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
      quoted: quote_trail?,
      last_message: voice_note? && @spoken.present? ? "[áudio] #{@spoken}" : describe(@message),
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
      content = (@spoken || @message.content).to_s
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

  def voice_note?
    attachment_types.include?('audio')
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

  def result(action, reason, source: 'regra', confidence: nil, detail: nil, caio: nil)
    Result.new(action: action, reason: reason, stage: STAGE_FOR_TRAIL[@trail], trail: @trail, source: source,
               confidence: confidence, detail: detail, archived: @archived, caio: caio)
  end
end
