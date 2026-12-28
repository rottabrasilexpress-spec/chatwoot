# Decides whether a client message puts the conversation in Caio Atenção, and
# why. It only reads: the processor applies the outcome, and the audit runs it
# over past messages without changing anything.
#
# Phases of a conversation:
#   archived    archived, or a new conversation of a contact who was archived;
#               any real return from the client (not a bare "ok") counts.
#   closed      client already closed or the service was finished;
#   post_quote  a quote with values was sent (budget labels or the message);
#   pre_quote   everything else.
# Closing intent, documents, payment, contract, complaints and asking for a
# person count in every phase. The rest counts only after a quote.
class Rotta::AutomaticLabels::CaioDecision
  BUDGET_STAGES = %w[kelvin orcamento-feito orcamento-tentativa-2 orcamento-tentativa-3 orcamento-tentativa-4
                     orcamento-5-dias orcamento-10-dias orcamento-15-dias orcamento-instantaneo mudanca-futura emitir-contrato].freeze
  QUOTE_STAGES = (BUDGET_STAGES - ['kelvin']).freeze
  CLOSED_STAGES = %w[clientes-fechados finalizados].freeze
  ARCHIVED_LABELS = %w[arquivado arquivados].freeze
  ARCHIVED_PATTERN = '(^|,)(\\[[0-9]+\\] |[0-9]+-)?arquivados?(,|$)'.freeze
  LLM_MIN_CONFIDENCE = 0.75
  IMAGE_MIN_CONFIDENCE = 0.7
  RECOVERY_WINDOW_INCOMING = 3
  QUOTE_VALUE = 'R[$][[:space:]]*[0-9]'.freeze
  QUOTE_WORDS = '(or[çc]amento|proposta|valor|frete|op[çc][ãa]o|total|investimento|fica|ficou|sai |pre[çc]o)'.freeze
  PRE_QUOTE_HEADER = 'pr[ée][[:space:]‐‑–—-]*or[çc]amento'.freeze
  QUOTE_MARKERS = '(or[çc]amento (final|atualizado)|proposta (comercial|final)|forma (e m[ée]todo )?de pagamento|' \
                  'op[çc][ãa]o[[:space:]]*[0-9][^a-z]{0,6}[(]?R[$])'.freeze
  CANCEL = /\bcancel\w*/
  # A closed client can give up without the word "cancelar": "desisti da
  # mudança", "fechei com outra", "quero meu sinal de volta".
  CLOSED_EXIT = /\b(?:desist\w*|devolv\w*|devoluc\w*|estorn\w*|reembols\w*|ressarc\w*|(?:sinal|dinheiro|valor)\ de\ volta|
                    nao\ (?:vou|vamos|iremos|vai|quero|queremos)\ mais\ (?:me\ |nos\ )?(?:mudar|viajar|fazer|levar|ir))\b/x
  CLOSED_EXIT_MIN_CONFIDENCE = 0.6
  # A closed client changes the day, the address or the list without saying
  # "remarcar": "dá pra ser dia 10 em vez do dia 5?", "só recebo a chave dia 15".
  CLOSED_NEW_DAY = /
    \b(?:adiar|adiamos|adiei|antecipar|adiantar)\b|\b(?:outr[ao]|nov[ao])\ (?:data|dia)\b|
    \b(?:em\ vez|ao\ inves|no\ lugar)\ d[eo]\ dia\b|\b(?:mudar|trocar|passar|alterar)\ (?:\w+\ ){0,3}(?:pra|para|pro|do|o)\ (?:o\ )?dia\b|
    \b(?:pode|poderia|consegue|conseguem|da\ pra|da\ para|tem\ como|teria\ como)\ (?:ser|vir|coletar|buscar|fazer)\ (?:\w+\ ){0,3}dia\ \d|
    \bso\ (?:\w+\ ){0,4}(?:dia\ \d|depois\ do\ dia|a\ partir\ do?\ dia)|\btem\ que\ ser\ (?:\w+\ ){0,2}(?:dia|antes|depois)\b|
    \bnao\ (?:vai\ dar|da|consigo|vou\ conseguir|vou\ estar)\ (?:\w+\ ){0,4}(?:dia\ \d|nesse\ dia|nessa\ data)
  /x
  CLOSED_NEW_TERMS = /
    \bmud(?:ou|ei|amos|ar|aram)\ (?:\w+\ ){0,2}endereco\b|\b(?:outro|novo)\ endereco\b|
    \b(?:colocar|levar|incluir|acrescentar|adicionar|mandar)\ (?:tambem\ )?mais\ (?:um|uma|uns|umas|dois|duas|\d+|alguns|algumas|coisas?|itens)\b|
    \b(?:incluir|acrescentar|adicionar|tirar|retirar|remover)\ (?:\w+\ ){0,2}(?:item|itens|movel|moveis|ajudantes?|montagem|desmontagem|caixas?|moto)\b
  /x
  # A closed client also tells things no word list knows: "está faltando uma
  # caixa", "a entrega agora é em outro apartamento". One went three days
  # without an answer. When nobody replies, the AI reads what they wrote.
  CLOSED_STATEMENT_WORDS = 3
  NOT_WRITTEN = /\bmensagem\ (?:deletada|fixada|desafixada)\b|\bwhatsapp\ call\b|\bphone(?:\ \([^)]*\))?:/x
  SERIOUS_COMPLAINT = /\b(?:reclama\w*|descaso|pessim[oa]|horrivel|falta\ de\ respeito|enganad\w*|golpe|procon|reclame\ aqui)\b/x
  # A voice note arrives as "[audio]", or as "[AudioMessage]" while its file is
  # still being synced. The assistant already transcribes it to answer, so the
  # decision waits for that answer instead of paying for a second transcription.
  AUDIO_PLACEHOLDER = /\A\s*(?:\[(?:audio|áudio)(?:message)?\]|📁\s*audiomessage)\s*\z/i
  AUDIO_PENDING = 'audio_aguardando_resposta_da_ia'.freeze
  REVISION = 'reajuste_com_a_ia'.freeze
  # A pre-quote and a recalculation belong to Kelvin (the assistant and the
  # calculator): Caio never comes in while KELVIN is on the conversation, nor
  # before the conversation reached a quote stage (see #kelvin_track?).
  # The one exception (Kelvin, 28/12/2026): a client who already has a quote and
  # clearly wants to close calls Caio, and KELVIN stays.
  KELVIN_TRACK = 'pre_orcamento_ou_recalculo_e_do_kelvin'.freeze
  CLOSING = %w[quer_fechar aceite].freeze
  CLOSING_MIN_CONFIDENCE = 0.8
  KELVIN_NOTE = 'O dono está revendo o valor ou a lista deste cliente. Confirmar o resumo do pré-orçamento, a lista, os ajudantes ou a ' \
                'data ("sim", "isso", "fechado", "pode calcular") não é fechar. Só fecha quem aceita o valor já enviado ou diz que quer contratar.'.freeze
  # The AI read what a closed client wrote and nobody has to see it.
  READ_WITHOUT_NEED = 'fechado_sem_necessidade'.freeze
  AUDIO_NOTE = '[O cliente mandou um áudio. Não há transcrição: entenda o que ele disse pela resposta da assistente.]'.freeze
  AUDIO_REPLY_WINDOW = 15.minutes
  AUDIO_REPLY_MESSAGES = 5
  LONG_TEXT = 280
  LONG_TEXT_CHECKED = %w[contrato reclamacao].freeze
  OFFER_TO_ADVANCE = /
    \b(?:(?:podemos|posso|quer|deseja|vamos|gostaria\ de)\s+(?:\w+\s+){0,2}
         (?:seguir|prosseguir|dar\ andamento|reservar|agendar|fechar|confirmar|garantir|montar\ o\ contrato|
            gerar\ o\ contrato|preparar\ o\ contrato|emitir\ o\ contrato|enviar\ o\ contrato|mandar\ o\ contrato)|
       qual\s+(?:\w+\s+){0,2}opc\w+|fechado\ entao|posso\ confirmar|
       confirma\w*\s+(?:a\ data|a\ reserva|o\ agendamento|pra\ mim|para\ mim))\b
  /x
  DOCUMENT_REQUEST = /\b(?:document\w*|rg|cpf|cnh|identidade|comprovante|contrato\ assinado|assinatura|foto\ do\ documento)\b/x

  Rules = Rotta::AutomaticLabels::CaioRules
  Classifier = Rotta::AutomaticLabels::HumanNeedClassifier

  Outcome = Struct.new(:apply, :category, :reason, :detail, :source, :confidence, :phase, :recovered,
                       :archived_at, :archived_conversation_id, :skip_reason, :wait_for_reply, :excerpt,
                       keyword_init: true) do
    def apply?
      apply == true
    end

    def to_attributes(message)
      {
        'category' => category,
        'reason' => reason,
        'detail' => detail.presence,
        'source' => source,
        'confidence' => confidence,
        'phase' => phase,
        'message_id' => message.id,
        'excerpt' => excerpt.presence,
        'applied_at' => Time.current.iso8601,
        'recovered_from_archive' => recovered == true,
        'archived_at' => archived_at.presence,
        'archived_conversation_id' => archived_conversation_id
      }.compact
    end

    def log_metadata
      {
        'category' => category,
        'reason' => apply? ? reason : skip_reason,
        'detail' => detail.to_s.first(240).presence,
        'source' => source,
        'confidence' => confidence,
        'phase' => phase,
        'recovered_from_archive' => (recovered == true ? true : nil)
      }.compact
    end
  end

  # labels: the labels to judge by (the audit passes the labels without
  # Caio Atenção, as if it had not been applied yet, and ArchiveResume the
  # stage an archived client was in). text: what a voice note says.
  def initialize(message, llm: true, classifier: nil, labels: nil, text: nil)
    @message = message
    @conversation = message.conversation
    @llm = llm && Classifier.available?
    @classifier = classifier || Classifier.new
    @labels = labels
    @text = text
  end

  def call
    return skip('nao_e_mensagem_do_cliente') unless client_message?

    @analysis = Rules.analyze(text)
    return skip('resposta_automatica') if @analysis.auto_reply

    phase = detect_phase
    return archived_outcome if phase == 'archived'

    sibling = archived_sibling
    return recovery_outcome(sibling) if sibling
    return no_contract_outcome(phase) if no_contract?(phase)
    return closing_with_kelvin(phase) if kelvin_track?(phase)

    main_outcome(phase)
  end

  # He sent everything for the contract, nobody made it, and he believes the move
  # is on: Caio, in any stage and out of the archive too (28/12/2026).
  NO_CONTRACT = 'sem_contrato'.freeze
  BELIEVES = /
    \b(?:confirmad\w*|confirma|combinado|de\ pe|tudo\ certo|certo\ ne|amanha|hoje|no\ aguardo|aguardando|esperando|aguardo|
       que\ horas?|horario|motorista|caminhao|contrato|coleta|buscar|retirada|mudanca|dia\ \d{1,2})\b
  /x
  NO_CONTRACT_EVERY = 12.hours
  # Without a contract these say the same thing, and less clearly.
  SAME_AS_NO_CONTRACT = %w[remarcacao contrato quer_fechar quer_fechar_com_empecilho aceite].freeze

  def self.no_contract(state, message)
    day = state.wanted_day
    detail = "Mandou os dados em #{state.data_sent_at.in_time_zone('America/Sao_Paulo').strftime('%d/%m')} e não tem contrato" \
             "#{day ? ". Espera a coleta em #{day.strftime('%d/%m')}" : ''}"
    words = Rules.clean(message.content).squish.first(280)
    Outcome.new(apply: true, category: NO_CONTRACT, reason: Rules::CATEGORIES[NO_CONTRACT], detail: detail, source: 'contexto',
                confidence: 1.0, excerpt: words.presence)
  end

  # The client asked or chased something and nobody answered.
  def unanswered_outcome(minutes)
    phase = detect_phase
    return skip(KELVIN_TRACK, phase) if kelvin_track?(phase)
    return closed_statement_outcome(minutes) if closed_statement?

    Outcome.new(apply: true, category: 'sem_resposta', reason: Rules::CATEGORIES['sem_resposta'],
                detail: "Sem resposta há #{minutes} minutos", source: 'tempo', confidence: 1.0,
                phase: phase, excerpt: excerpt)
  end

  # A closed client wrote something that is not a question, a thanks or a
  # chase: only the AI can tell whether somebody has to see it.
  def closed_statement?
    @analysis ||= Rules.analyze(text)
    return false unless detect_phase == 'closed'
    return false if @analysis.auto_reply || @analysis.idle? || @analysis.greeting || @analysis.chase
    return false if @analysis.text.include?('?') || @analysis.text.match?(NOT_WRITTEN)

    @analysis.text.scan(/[a-z]{2,}/).size >= CLOSED_STATEMENT_WORDS
  end

  # What arrives while the conversation is already in Caio Atenção because of
  # the price, and the answer about the price does not settle: a document, a
  # request for a person, a serious complaint, a closed client giving up or
  # moving the date. "Alguma novidade?" is the client waiting for that very
  # answer, so it changes nothing.
  def waiting_outcome
    return unless client_message?

    @analysis = Rules.analyze(text)
    return if @analysis.auto_reply

    phase = detect_phase
    media = (attachments_of('file') + attachments_of('image')).any?
    document = attachment_outcome(phase) if media
    return document if document&.apply?

    closed = closed_waiting_outcome(phase) if phase == 'closed'
    return closed if closed&.apply?
    return applied('reclamacao', phase) if @analysis.text.length <= LONG_TEXT && @analysis.text.match?(SERIOUS_COMPLAINT)

    applied('pediu_atendente', phase) if asks_for_person?
  end

  # Judges a voice note by how the assistant answered it.
  # replies: the company messages sent after the audio.
  def audio_reply_outcome(replies = audio_replies)
    @analysis = Rules.analyze(text)
    phase = detect_phase
    kelvin = kelvin_track?(phase)
    return skip(KELVIN_TRACK, phase) if kelvin && phase != 'post_quote'
    # Whatever he said, he is waiting for a contract nobody made.
    return no_contract_outcome(phase) if phase == 'post_quote' && contract_state.waiting? && !told_no_contract?

    # An audio sent back by an attendant says nothing about what the client said.
    reply = Array(replies).filter_map { |item| Rules.clean(item.content).sub(/\A\s*\[(?:audio|áudio)\]/i, '').gsub(/\s+/, ' ').strip.presence }
                          .join(' ').first(Classifier::MAX_MESSAGE_CHARS)
    return skip('audio_sem_resposta_da_ia', phase) if reply.blank?
    return closing_confirmed('quer_fechar', phase, last_message: AUDIO_NOTE, assistant_reply: reply) if kelvin
    return audio_fallback(phase, 'IA indisponível') unless @llm

    decision = @classifier.call(llm_context(phase, nil).merge(last_message: AUDIO_NOTE, assistant_reply: reply))
    if decision.needs_human? && decision.confidence >= LLM_MIN_CONFIDENCE && decision.category != 'revisao_orcamento'
      return applied(decision.category, phase, source: 'ia', confidence: decision.confidence,
                                               detail: "Pelo áudio: #{decision.reason}".first(240))
    end

    skip('ia_sem_necessidade', phase, detail: decision.reason, confidence: decision.confidence)
  rescue Classifier::Error => e
    audio_fallback(phase, e.message)
  end

  # Judges a closed client's voice note by its transcription. A person usually
  # talks to closed clients, so no assistant answer tells what the audio said.
  # Only giving up and changing the date count: the rest is daily talk.
  def closed_voice_outcome(spoken)
    @text = spoken.to_s
    @analysis = Rules.analyze(@text)
    phase = detect_phase
    return skip('nao_esta_fechado', phase) unless phase == 'closed'
    return applied('remarcacao', phase, detail: 'Pelo áudio') if @analysis.text.match?(Rules::RESCHEDULE)
    return skip('audio_sem_desistencia', phase) unless @analysis.text.match?(CANCEL) || closed_exit_signal? || closed_change

    closed_exit_outcome(phase)
  end

  def audio_replies
    company_messages_after.where('messages.created_at <= ?', @message.created_at + AUDIO_REPLY_WINDOW)
                          .reorder(:created_at, :id).limit(AUDIO_REPLY_MESSAGES).to_a
  end

  private

  # A complaint, a document, a payment or asking for a person keeps its own reason.
  def no_contract?(phase)
    return false if phase == 'closed' || @audio_pending || @analysis.decline || attachments_of('file').any?
    return false if (@analysis.categories(Rules::ANY) - SAME_AS_NO_CONTRACT).any?
    return false unless @analysis.question || @analysis.chase || @analysis.text.match?(BELIEVES)

    contract_state.waiting? && !told_no_contract?
  end

  def no_contract_outcome(phase)
    self.class.no_contract(contract_state, @message).tap do |outcome|
      outcome.phase = phase
      outcome.excerpt = excerpt
    end
  end

  def contract_state
    @contract_state ||= RottaHub::ContractState.new(@conversation)
  end

  def told_no_contract?
    RottaAutomaticLabelLog.where(conversation_id: @conversation.id, status: 'applied').where('created_at > ?', NO_CONTRACT_EVERY.ago)
                          .exists?(["metadata->>'category' = ?", NO_CONTRACT])
  end

  # Without the AI, an audio after the quote still goes to Caio, as before.
  def audio_fallback(phase, reason)
    return applied('audio', phase, detail: "#{reason}; áudio depois do orçamento".first(240)) if phase == 'post_quote'

    skip('ia_indisponivel', phase, detail: reason)
  end

  def company_messages_after
    @conversation.messages.where(message_type: :outgoing, private: false).where.not(status: :failed)
                 .where('(messages.created_at, messages.id) > (?, ?)', @message.created_at, @message.id)
  end

  # KELVIN is on the conversation. The rules find who may be closing, the AI
  # confirms: "fechado" there often only confirms the list of a recalculation.
  def closing_with_kelvin(phase)
    return skip(KELVIN_TRACK, phase) if phase != 'post_quote' || @analysis.decline
    # The processor reads it again once the assistant answers the audio.
    return skip(AUDIO_PENDING, phase) if @audio_pending && @analysis.empty?

    said = @analysis.categories(Rules::ANY) + @analysis.categories(Rules::POST)
    accepted = @analysis.acceptance && company_offered_to_advance?
    return skip(KELVIN_TRACK, phase) unless said.include?('quer_fechar') || accepted || contract_answer

    closing_confirmed(said.include?('quer_fechar') || !accepted ? 'quer_fechar' : 'aceite', phase)
  end

  def closing_confirmed(category, phase, extra = {})
    return skip(KELVIN_TRACK, phase, detail: 'sem IA para confirmar') unless @llm

    decision = @classifier.closing_decision(llm_context(phase, nil).merge(hint: KELVIN_NOTE).merge(extra))
    if decision.alert? && decision.confidence >= CLOSING_MIN_CONFIDENCE
      return applied(category, phase, source: 'ia', confidence: decision.confidence, detail: decision.reason)
    end

    skip(KELVIN_TRACK, phase, detail: decision.reason, confidence: decision.confidence)
  rescue Classifier::Error => e
    # Without the AI only "quero fechar" with no word about the price counts.
    clear = @analysis.categories(Rules::ANY).include?('quer_fechar') && @analysis.categories(Rules::POST).exclude?('negociacao')
    return applied(category, phase, detail: 'IA indisponível; aplicado pela regra') if clear

    skip(KELVIN_TRACK, phase, detail: e.message)
  end

  def main_outcome(phase)
    if phase == 'closed' && @analysis.text.match?(CANCEL)
      return applied('reclamacao', phase, detail: 'Cliente fechado falou em cancelar')
    end
    return closed_exit_outcome(phase) if contract_stage? && @analysis.decline
    return applied('remarcacao', phase) if phase == 'closed' && @analysis.text.match?(Rules::RESCHEDULE)

    strong = @analysis.categories(Rules::ANY).first
    # A long message describing the move ("espelho quebrado", "assinatura da
    # caixa") can hit these words by chance: the AI confirms when it is on.
    if strong && @llm && LONG_TEXT_CHECKED.include?(strong) && @analysis.text.length > LONG_TEXT
      return ask_llm(phase, hint: strong, fallback: strong)
    end
    # Before closing nothing was carried yet: the AI tells an item of the list
    # from a complaint.
    if strong == 'reclamacao' && @llm && phase != 'closed' && Rules.only_damage?(@analysis.text)
      return ask_llm(phase, hint: strong, fallback: strong)
    end
    return applied(strong, phase) if strong

    attachment = attachment_outcome(phase)
    return attachment if attachment

    if (phase == 'closed' || contract_stage?) && (closed_exit_signal? || closed_change)
      leaving = closed_exit_outcome(phase)
      return leaving if leaving.apply? || @analysis.decline
    end

    post = phase == 'post_quote'
    return applied('aceite', phase, source: 'contexto') if post && @analysis.acceptance && company_offered_to_advance?

    # "Gostei, vou olhar e aviso" is polite interest, not a request yet.
    direct = post ? (@analysis.categories(Rules::POST) - (@analysis.deferral ? ['interesse'] : [])).first : nil
    return applied(direct, phase) if direct
    contract = contract_answer unless phase == 'closed'
    return applied('quer_fechar', phase, source: 'contexto', detail: contract) if contract
    # A new or adjusted quote is the assistant's job: KELVIN comes with the
    # pre-quote it sends, and a recalculation never calls Caio.
    return skip(REVISION, phase) if @analysis.revision?
    # The processor judges it again once the assistant answers the audio.
    return skip(AUDIO_PENDING, phase, wait: post) if @audio_pending && @analysis.empty?
    if @analysis.idle? || (@analysis.greeting && !@analysis.question)
      return skip('sem_pedido', phase, wait: @analysis.chase && !@analysis.decline)
    end
    return post_quote_check(phase) if post
    return ask_llm(phase, hint: nil) if @analysis.hint && @llm

    skip('sem_sinal_de_fechamento', phase, wait: waits_for_reply?(phase))
  end

  def closed_waiting_outcome(phase)
    return applied('reclamacao', phase, detail: 'Cliente fechado falou em cancelar') if @analysis.text.match?(CANCEL)
    return applied('remarcacao', phase) if @analysis.text.match?(Rules::RESCHEDULE)

    closed_exit_outcome(phase) if closed_exit_signal? || closed_change
  end

  # "É urgente" asks for speed, and "aguardo o contato do setor" is a wait:
  # neither asks to talk to somebody else.
  def asks_for_person?
    asked = @analysis.text.gsub(/\b(?:com )?(?:urgente|urgencia)\b/, ' ')
    asked.match?(Rules::HUMAN) && !asked.match?(/\b(?:aguard|esper)\w*/)
  end

  def closed_exit_signal?
    @analysis.refusal_words || @analysis.text.match?(CLOSED_EXIT)
  end

  # What a closed client wants to change, as the reason shown to Caio.
  def closed_change
    return 'remarcacao' if @analysis.text.match?(CLOSED_NEW_DAY)

    'contrato' if @analysis.text.match?(CLOSED_NEW_TERMS)
  end

  # The contract is being made: who gives up here is as urgent as a closed client.
  def contract_stage?
    canonical_labels.include?('emitir-contrato')
  end

  # The words alone also show up in "já consegui o montador" or "devolver as
  # chaves": the AI reads the context. When it cannot answer, Caio is called,
  # because a cancellation nobody saw costs more than one extra alert.
  def closed_exit_outcome(phase)
    category = closed_exit_signal? ? 'reclamacao' : closed_change || 'reclamacao'
    doubt = category == 'reclamacao' ? 'pode estar desistindo' : 'pode querer mudar o combinado'
    return applied(category, phase, detail: "Cliente fechado #{doubt}") unless @llm

    decision = @classifier.closed_exit_decision(llm_context(phase, nil))
    if decision.alert? && decision.confidence >= CLOSED_EXIT_MIN_CONFIDENCE
      return applied(category, phase, source: 'ia', confidence: decision.confidence,
                                      detail: "Cliente fechado: #{decision.reason}".first(240))
    end

    skip('fechado_sem_desistencia', phase, detail: decision.reason, confidence: decision.confidence)
  rescue Classifier::Error => e
    applied(category, phase, detail: "Cliente fechado #{doubt} (IA indisponível: #{e.message})".first(240))
  end

  # Nobody answered: a problem, a change or a request has to reach Caio, and
  # "já envio" does not. The messages sent since this one are read together.
  def closed_statement_outcome(minutes)
    waited = "Cliente fechado escreveu e ninguém respondeu em #{minutes} minutos"
    return applied('sem_resposta', 'closed', source: 'tempo', detail: waited) unless @llm

    decision = @classifier.closed_unanswered_decision(llm_context('closed', nil).merge(last_message: written_since))
    unless decision.alert? && decision.confidence >= CLOSED_EXIT_MIN_CONFIDENCE
      return skip(READ_WITHOUT_NEED, 'closed', detail: decision.reason, confidence: decision.confidence)
    end

    applied('sem_resposta', 'closed', source: 'ia', confidence: decision.confidence,
                                      detail: "Sem resposta há #{minutes} minutos: #{decision.reason}".first(240))
  rescue Classifier::Error => e
    applied('sem_resposta', 'closed', source: 'tempo', detail: "#{waited} (IA indisponível: #{e.message})".first(240))
  end

  def written_since
    later = @conversation.messages.where(message_type: :incoming, private: false)
                         .where('(messages.created_at, messages.id) > (?, ?)', @message.created_at, @message.id)
                         .reorder(:created_at, :id).limit(Classifier::MAX_CONTEXT_MESSAGES)
    [excerpt(900), *later.map { |message| describe(message) }].compact_blank.join(' / ').first(Classifier::MAX_MESSAGE_CHARS)
  end

  def post_quote_check(phase)
    hint = @analysis.categories(Rules::CHECK).first
    unless @llm
      return applied(hint, phase) if hint

      return skip('sem_ia_para_confirmar', phase, wait: waits_for_reply?(phase))
    end

    ask_llm(phase, hint: hint, fallback: hint)
  end

  def ask_llm(phase, hint:, fallback: nil)
    decision = @classifier.call(llm_context(phase, hint))
    if decision.needs_human? && decision.confidence >= LLM_MIN_CONFIDENCE && decision.category != 'revisao_orcamento'
      return applied(decision.category, phase, source: 'ia', confidence: decision.confidence, detail: decision.reason)
    end

    skip('ia_sem_necessidade', phase, wait: waits_for_reply?(phase),
                                      detail: decision.reason, confidence: decision.confidence)
  rescue Classifier::Error => e
    return applied(fallback, phase, detail: 'IA indisponível; aplicado pela regra') if fallback

    skip('ia_indisponivel', phase, wait: waits_for_reply?(phase), detail: e.message)
  end

  # A question or a chase that, left unanswered for a while, needs Caio:
  # any question after the quote; before it, a chase ("e o valor?") or a
  # price question once the pre-quote summary went out. People answer a closed
  # client by hand, with the assistant off: "que dia chega a mudança?" went
  # days without an answer. What is not a question is read by the AI later.
  def waits_for_reply?(phase)
    return false if @analysis.decline
    return true if @analysis.chase
    return @analysis.question if phase == 'post_quote'
    return closed_statement? || (@analysis.text.include?('?') && !@analysis.greeting) if phase == 'closed'

    phase == 'pre_quote' && @analysis.question && @analysis.text.match?(Rules::QUOTE_TOPIC) && pre_quote_sent?
  end

  def pre_quote_sent?
    company_messages.where('left(messages.content, 150) ~* ?', PRE_QUOTE_HEADER).exists?
  end

  # While KELVIN is on the conversation (a pre-quote or a recalculation is
  # being made), or before any quote stage at all, the client is Kelvin's.
  # A quote stage label (orçamento feito, 5 dias, ...) keeps Caio's rules even
  # when the quote itself is not among the messages.
  def kelvin_track?(phase)
    return false unless %w[pre_quote post_quote].include?(phase)
    return true if canonical_labels.include?('kelvin')

    phase == 'pre_quote' && !canonical_labels.intersect?(QUOTE_STAGES)
  end

  def archived_outcome
    return skip('arquivado_sem_pedido', 'archived') if archived_idle?

    refusal = archived_ai_refusal
    return refusal if refusal

    applied(recovery_category, 'archived', source: @archived_ai_source || 'regra', recovered: true,
                                           archived_at: @conversation.additional_attributes.to_h['rotta_archived_at'],
                                           archived_conversation_id: @conversation.display_id)
  end

  def recovery_outcome(sibling)
    return skip('arquivado_sem_pedido', 'archived') if archived_idle?

    refusal = archived_ai_refusal
    return refusal if refusal

    applied(recovery_category, 'archived', source: @archived_ai_source || 'regra', recovered: true,
                                           archived_at: sibling.additional_attributes.to_h['rotta_archived_at'],
                                           archived_conversation_id: sibling.display_id)
  end

  # Before taking a client out of the archive, the AI reads the conversation:
  # a thanks, a holiday wish or a goodbye answering our farewell is not a
  # return. Documents and voice notes waiting for transcription skip the check;
  # if the AI is down, the rule decides, so a real return is never lost.
  def archived_ai_refusal
    return unless @llm
    return if @audio_pending || attachments_of('file').any?

    hint = @analysis.categories(Rules::ANY, Rules::POST).first
    decision = @classifier.call(llm_context('archived', hint))
    # The prompt answers "no" to a change in the quote because the assistant
    # does it, but the assistant is off in the archive: it is a return too. And
    # a doubtful "yes" is still a yes: here a wrong alert costs less than a
    # client nobody sees.
    if decision.needs_human? || decision.category == 'revisao_orcamento'
      @archived_ai_source = 'ia'
      return
    end

    skip('ia_sem_retorno', 'archived', detail: decision.reason, confidence: decision.confidence)
  rescue Classifier::Error
    nil
  end

  def recovery_category
    @analysis.categories(Rules::ANY, Rules::POST).first ||
      (attachments_of('file').any? ? 'documento' : 'retorno_arquivado')
  end

  # A bare "ok/obrigado", a refusal or a "vou pensar" is not a return.
  def archived_idle?
    # A transcribed audio is judged by what was said; other media always count.
    return false if (attachment_types - ['audio']).any? || @audio_pending

    @analysis.idle?
  end

  # A new conversation of a contact whose earlier conversation is archived.
  def archived_sibling
    return if @conversation.contact_id.blank?
    return if (canonical_labels & (BUDGET_STAGES + CLOSED_STAGES)).any?
    return if prior_messages.where(message_type: :incoming).count >= RECOVERY_WINDOW_INCOMING

    Conversation.where(account_id: @conversation.account_id, contact_id: @conversation.contact_id)
                .where.not(id: @conversation.id)
                .where('conversations.created_at < ?', @conversation.created_at)
                .where('conversations.cached_label_list ~* ?', ARCHIVED_PATTERN)
                .reorder(last_activity_at: :desc)
                .first
  end

  def attachment_outcome(phase)
    files = attachments_of('file')
    return applied('documento', phase, detail: files.filter_map { |item| filename(item) }.join(', ').presence) if files.any?

    image = attachments_of('image').first
    return unless image

    verdict = image_verdict(image)
    if verdict
      return unless verdict.document? && verdict.confidence >= IMAGE_MIN_CONFIDENCE

      category = verdict.kind == 'comprovante' ? 'comprovante' : 'documento'
      return applied(category, phase, source: 'ia', confidence: verdict.confidence, detail: verdict.reason)
    end
    return applied('documento', phase, source: 'contexto', detail: 'Imagem enviada depois de a empresa pedir documentos') if
      company_requested_documents?

    nil
  end

  def image_verdict(image)
    return unless @llm && image.file.attached?

    blob = image.file.blob
    return if blob.byte_size.to_i > Classifier::MAX_IMAGE_BYTES

    @classifier.classify_image(bytes: blob.download, content_type: blob.content_type, caption: @message.content)
  rescue Classifier::Error, ActiveStorage::FileNotFoundError => e
    @vision_error = e.message
    nil
  end

  def detect_phase
    labels = canonical_labels
    return 'archived' if labels.intersect?(ARCHIVED_LABELS)
    return 'closed' if labels.intersect?(CLOSED_STAGES)
    # Budget labels are set before the values go out, so only the messages
    # themselves (or a contract being issued) prove a quote was sent.
    return 'post_quote' if labels.include?('emitir-contrato') || quote_sent_before?

    'pre_quote'
  end

  def quote_sent_before?
    with_value = company_messages.where('messages.content ~* ?', QUOTE_VALUE)
                                 .where('messages.content ~* ?', QUOTE_WORDS)
                                 .where('left(messages.content, 150) !~* ?', PRE_QUOTE_HEADER)
    with_value.exists? || company_messages.where('messages.content ~* ?', QUOTE_MARKERS)
                                          .where('left(messages.content, 150) !~* ?', PRE_QUOTE_HEADER).exists?
  end

  def company_offered_to_advance?
    Rules.normalize(last_company_contents(1).first).match?(OFFER_TO_ADVANCE)
  end

  # The company asked for the address or the document "pra montar o contrato" and
  # the client is sending it: that is closing, whatever the words.
  CONTRACT_DETAILS = { dados: 'Mandou os dados para o contrato', promessa: 'Vai mandar o que falta para o contrato' }.freeze

  def contract_answer
    return if @analysis.decline

    answer = Rules.contract_answer(@analysis.text)
    CONTRACT_DETAILS[answer] if answer && last_company_contents(4).any? { |content| Rules.contract_ask?(content) }
  end

  def company_requested_documents?
    last_company_contents(3).any? { |content| Rules.normalize(content).match?(DOCUMENT_REQUEST) }
  end

  def last_company_contents(limit)
    company_messages.reorder(created_at: :desc, id: :desc).limit(limit).pluck(:content)
  end

  def company_messages
    prior_messages.where(message_type: :outgoing, private: false).where.not(status: :failed)
  end

  def prior_messages
    @conversation.messages.where('(messages.created_at, messages.id) < (?, ?)', @message.created_at, @message.id)
  end

  def llm_context(phase, hint)
    recent = prior_messages.where(private: false, message_type: [:incoming, :outgoing]).where.not(status: :failed)
                           .reorder(created_at: :desc, id: :desc).limit(Classifier::MAX_CONTEXT_MESSAGES).to_a.reverse
    {
      phase: phase,
      hint: hint && Rules::CATEGORIES[hint],
      negotiation: Rotta::AutomaticLabels::RejectionArchive.negotiation_note(@message),
      last_message: excerpt(900),
      recent_messages: recent.map do |message|
        { role: message.message_type == 'incoming' ? 'cliente' : 'empresa', content: describe(message) }
      end
    }
  end

  def describe(message)
    content = Rules.clean(message.content).gsub(/\s+/, ' ').strip
    types = message.attachments.map(&:file_type).map(&:to_s)
    return content if types.empty?

    [content.presence, "[anexo: #{types.join(', ')}]"].compact.join(' ')
  end

  # A voice note is never transcribed here: see AUDIO_PLACEHOLDER.
  def text
    @text ||= begin
      content = @message.content.to_s
      placeholder = content.match?(AUDIO_PLACEHOLDER)
      # The file of a voice note is synced after the message: until then only
      # the placeholder says it is an audio.
      @audio_pending = attachments_of('audio').any? || placeholder
      placeholder ? '' : content
    end
  end

  def client_message?
    @message.message_type == 'incoming' && !@message.private? && [nil, 'text'].include?(@message.content_type)
  end

  def attachments_of(type)
    @message.attachments.select { |attachment| attachment.file_type.to_s == type }
  end

  def attachment_types
    @attachment_types ||= begin
      types = @message.attachments.map { |attachment| attachment.file_type.to_s }
      types.empty? && @message.content.to_s.match?(AUDIO_PLACEHOLDER) ? ['audio'] : types
    end
  end

  def filename(attachment)
    attachment.file.attached? ? attachment.file.filename.to_s : nil
  end

  def excerpt(limit = 280)
    cleaned = Rules.clean(text).gsub(/\s+/, ' ').strip
    cleaned = "[#{attachment_types.uniq.join(', ')}]" if cleaned.blank? && attachment_types.any?
    cleaned.first(limit)
  end

  def canonical_labels
    @canonical_labels ||= Array(@labels || @conversation.label_list).map do |label|
      I18n.transliterate(label.to_s).downcase.gsub(/[^a-z0-9]+/, '-').gsub(/^-|-$/, '').sub(/\A\d+-/, '')
    end
  end

  def applied(category, phase, source: 'regra', confidence: 1.0, detail: nil, recovered: false, archived_at: nil,
              archived_conversation_id: nil)
    Outcome.new(apply: true, category: category, reason: Rules::CATEGORIES.fetch(category, Rules::CATEGORIES['ia']),
                detail: detail, source: source, confidence: confidence, phase: phase, recovered: recovered,
                archived_at: archived_at, archived_conversation_id: archived_conversation_id, excerpt: excerpt)
  end

  def skip(reason, phase = nil, wait: false, detail: nil, confidence: nil)
    Outcome.new(apply: false, skip_reason: reason, phase: phase, wait_for_reply: wait == true, detail: detail,
                confidence: confidence, excerpt: client_message? ? excerpt : nil)
  end
end
