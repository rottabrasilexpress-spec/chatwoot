# A client who leaves the move for later goes to "Mudança futura", with or
# without a quote ("somente no ano que vem", "não planejo mudança para os
# próximos meses"). Until 28/12/2026 only n8n did it, after a quote and only
# when the client said a date: the others stayed in the fixed follow-up and were
# archived about two weeks later.
#
# RejectionArchive calls it once it knows that the message is not a refusal: the
# same wait, the same client text, voice notes included. The words only call the
# AI, which decides. The month the client gives sets the follow-up; without one
# the queue asks later (and the assistant asks at once, in her own answer).
class Rotta::AutomaticLabels::Postponed
  LABEL = RottaFollowUp::Future::LABEL
  MIN_CONFIDENCE = 0.85
  # The message also reads as a refusal: later, not never, only when it is clear.
  OVER_REFUSAL = 0.9
  # A move closer than this stays in the trail of the quote (same as n8n).
  NEAR_DAYS = 27
  FAR_DAYS = 1000
  # Kelvin still has a value to send: the client waits for it.
  WAITING_VALUE = 'kelvin'.freeze
  CAIO = 'caio-atencao'.freeze
  KEEPS_CAIO = %w[reclamacao pediu_atendente].freeze

  LATER = /
    \b(?:ano|mes)\ que\ vem\b|\bproxim[oa]s?\ (?:ano|mes|meses|semestre)\b|\boutro\ (?:ano|mes)\b|\bano\ novo\b|\bsegundo\ semestre\b|
    \bmais\ (?:pra|para|p)\ ?(?:a\ )?(?:frente|adiante)\b|\bfutur(?:amente|o)\b|
    \b(?:adi|posterg|prorrog)(?:ar|ei|amos|ou|ad[ao]|aremos|arei|ando|amento)\b|
    \b(?:daqui|em|uns|por)\ (?:a\ )?(?:uns\ |umas\ )?(?:\d+|um|dois|tres|quatro|cinco|seis|alguns|mais)\ (?:a\ \d+\ )?mes(?:es)?\b|
    \btao\ cedo\b|\bpor\ enquanto\b|\bpor\ agora\b|\bno\ momento\b|\bmomentaneamente\b|\brever\ (?:os\ |meus\ |nossos\ )?planos\b|
    \b(?:sem|nao\ (?:tenho|temos|tem|sei|sabemos)|ainda\ nao)\b[^.!?]{0,30}\b(?:data|previsao|quando|prazo|mes)\b|
    \bquando\ (?:eu\ |a\ gente\ |nos\ |estiver|for\b|tiver|souber|decidir|definir|receber|sair|confirmar|chegar|vender|liberar)|
    \b(?:depois|apos|passar|passando)\ (?:d[aeo]s?\ |o\ |as\ )?(?:carnaval|pascoa|festas|ferias|virada|natal|\w+\ mes)\b|
    \b(?:fic(?:a|ou|ara)|deix(?:ar|ei|amos|a|ou)|vai\ ser|sera|so)\ (?:mesmo\ )?(?:pra|para|em|la\ (?:pra|para|em)|no|depois)\b|
    \bmais\ (?:perto|proximo)\ (?:d[ao]|eu)\b|\boutr[ao]\ (?:momento|hora|epoca)\b
  /x
  # Clear on its own, even as the answer to "para quando é a mudança?".
  CLEAR = /
    \bano\ que\ vem\b|\bproxim[oa]s?\ (?:ano|meses|semestre)\b|\bmais\ (?:pra|para|p)\ ?(?:a\ )?(?:frente|adiante)\b|\bfuturamente\b|
    \b(?:adi|posterg|prorrog)(?:ar|ei|amos|ou|ad[ao]|aremos|arei|ando|amento)\b|\btao\ cedo\b|\boutr[ao]\ (?:momento|hora|epoca)\b|
    \brever\ (?:os\ |meus\ |nossos\ )?planos\b|\bnao\ (?:vou|vamos|planejo|pretendo|iremos)\ (?:mais\ )?(?:me\ |nos\ )?mudar\b|\bplanejo\ mudanca\b
  /x
  ASKED_DATE = /\b(?:data|dia|quando|mes|previsao)\b[^?]{0,120}\?/
  # "Março", "lá pra abril": alone they only mean something once the client has
  # already left the move for later.
  MONTH = /\b(?:janeiro|fevereiro|marco|abril|maio|junho|julho|agosto|setembro|outubro|novembro|dezembro|meio\ do\ ano|fim\ do\ ano|
              carnaval|pascoa|\d{1,2}\ ?\/\ ?(?:\d{4}|\d{1,2}))\b/x

  def self.gate?(text, waiting: false)
    text = Rotta::AutomaticLabels::CaioRules.normalize(text)
    return false if text.match?(Rotta::AutomaticLabels::CaioRules::AUTO_REPLY)

    text.match?(LATER) || (waiting && text.match?(MONTH))
  end

  def self.waiting?(conversation)
    conversation.label_list.any? { |label| RottaFollowUp::Future.key(label) == LABEL }
  end

  # Still collecting the data of the first quote: "ainda sem data" and "final de
  # fevereiro" answer the assistant's question, nobody left anything for later.
  def self.collecting?(text, last_question, labels)
    return false if labels.intersect?(Rotta::AutomaticLabels::Processor::BUDGET_STAGES)

    rules = Rotta::AutomaticLabels::CaioRules
    rules.normalize(last_question).match?(ASKED_DATE) && !rules.normalize(text).match?(CLEAR)
  end

  # The month the client gave as { date:, precision: }, nil when it is not a
  # date to wait for, :near when the move is about to happen.
  def self.date_of(decision, today)
    if decision.day.present?
      day = Date.iso8601(decision.day)
      return nil if day < today || day > today + FAR_DAYS

      return { date: day.iso8601, precision: 'day' }
    end
    return nil if decision.month.blank?

    first = Date.strptime(decision.month, '%Y-%m')
    return nil if first.end_of_month < today || first > today + FAR_DAYS
    return :near if (first - today).to_i < NEAR_DAYS

    { date: first.iso8601, precision: 'month' }
  rescue ArgumentError
    nil
  end

  def initialize(message, classifier:, queue: nil)
    @message = message
    @conversation = message.conversation
    @account = message.account
    @classifier = classifier
    @queue = queue || RottaFollowUp::Future.new(@account, nil)
  end

  # What to log, nil when the message has nothing to do with leaving it for later.
  # text: what the client wrote or said; context: the one given to the AI.
  # refused: the AI also read a refusal in it.
  def call(text, context, refused: false)
    waiting = self.class.waiting?(@conversation)
    return nil unless self.class.gate?(text, waiting: waiting)
    # The move goes on with somebody else: the stage is in that conversation.
    return (refused ? nil : { 'adiou' => 'segue_com_outra_pessoa' }) if !waiting && Rotta::LinkedQuotes::Store.handed_over?(@conversation.contact)
    return nil if keys.include?(WAITING_VALUE) || self.class.collecting?(text, last_question(context), keys)

    decision = @classifier.postponed_decision(context.merge(today: today))
    return nil unless decision.later? && decision.confidence >= (refused ? OVER_REFUSAL : MIN_CONFIDENCE)

    found = self.class.date_of(decision, today)
    log = { 'quando' => decision.said, 'mes' => decision.month, 'dia' => decision.day, 'confianca' => decision.confidence,
            'motivo' => decision.reason }.compact_blank
    return log.merge('adiou' => 'mudanca_perto') if found == :near
    # A day the client marked is Caio's (n8n puts his label), unless he is only
    # answering when the move he had left for later will be.
    return log.merge('adiou' => 'dia_marcado') if !waiting && found && found[:precision] == 'day'
    return log.merge('adiou' => 'ja_estava_sem_data') if waiting && found.nil?

    move!(waiting)
    log.merge('adiou' => 'aplicado', 'fila' => write_date(found, decision.said), 'labels' => @conversation.label_list.to_a)
  end

  private

  def last_question(context)
    Array(context[:recent_messages]).reverse.find { |item| item[:role] == 'empresa' }.to_h[:content]
  end

  # The date goes to the queue; if n8n is down, the label alone is enough for
  # the queue to take the client in a few minutes, without the date.
  def write_date(found, said)
    @queue.set(@conversation, date: found&.fetch(:date), precision: found ? found[:precision] : 'none', said: said.presence, typed: false)
    'gravada'
  rescue RottaFollowUp::Future::Refused, RottaFollowUp::AdminClient::Error => e
    "falhou: #{e.message.first(120)}"
  end

  # Conversation#settle_rotta_future_label takes the stages of the follow-up off.
  def move!(waiting)
    return if waiting

    title = @account.labels.find { |label| RottaFollowUp::Future.key(label.title) == LABEL }&.title
    raise 'Etiqueta mudanca-futura não foi encontrada nesta conta.' unless title

    kept = @conversation.label_list.to_a
    kept = kept.reject { |label| RottaFollowUp::Future.key(label) == CAIO } unless keep_caio?
    @conversation.update_labels((kept + [title]).uniq)
    @conversation.reload
    raise 'A confirmação autoritativa das etiquetas falhou.' unless self.class.waiting?(@conversation)
  end

  # A complaint, a client who asked for a person or a label the team put still need Caio.
  def keep_caio?
    info = Rotta::PersonNeeded.new(@conversation).info
    info['source'] == 'manual' || KEEPS_CAIO.include?(info['category'])
  end

  def keys
    @conversation.label_list.map { |label| RottaFollowUp::Future.key(label) }
  end

  def today
    Time.current.in_time_zone('America/Sao_Paulo').to_date
  end
end
