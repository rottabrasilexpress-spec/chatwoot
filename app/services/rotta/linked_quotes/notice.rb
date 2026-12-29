# Calls Caio in the conversation of who came now, once for each person of the
# quote, through the same label and the same alert of the other reasons
# (Rotta::AutomaticLabels::Processor). A failure here never holds the answer.
class Rotta::LinkedQuotes::Notice
  LL = Rotta::LinkedQuotes
  LOG_KEY = 'caio_linked_quote'.freeze
  CATEGORY = 'vinculo'.freeze
  WHY = {
    'sigilo' => 'O que a pessoa escreveu pede cuidado. A Isabela não contou nada.',
    # In the conversation of who came: what the other one asked is not said here.
    'sigilo_de_quem_cotou' => 'Abra a conversa de quem pediu o orçamento antes de responder. A Isabela não contou nada.',
    'outra_pessoa' => 'Este cliente já está ligado a outra pessoa e agora passou outro número.',
    'outro_cliente' => 'Pediu para continuar em um número que já é de outro cliente, com mudança própria. A Isabela não ligou os dois.',
    'muitos_numeros' => 'Passou vários números diferentes. A Isabela não contou nada.',
    'muitos_chutes' => 'Errou a cidade ou a data várias vezes. A Isabela não contou nada.',
    'data_errada' => 'Acertou as cidades, mas errou o dia da coleta duas vezes. A Isabela não contou nada.',
    'desfeito' => 'A equipe já tinha desfeito este vínculo, e a pessoa pediu de novo.',
    'negou' => 'Quem pediu o orçamento escreveu que não conhece ou não autorizou.',
    'sem_orcamento' => 'Achei a pessoa, mas ela ainda não tem mudança anotada.',
    'finalizada' => 'A mudança dessa pessoa já foi finalizada. Pode ser uma mudança nova.',
    'contrato' => 'O contrato dessa mudança já está em andamento.',
    'nome' => 'O número existe, mas o nome informado não bate com o cadastro.'
  }.freeze

  def initialize(conversation, relation: '', name: '', source_id: '')
    @conversation = conversation
    @relation = relation
    @name = name
    @source_id = source_id
  end

  def confirmed(quoted, moves, move)
    call_caio(quoted, "Veio falar da mudança que #{who(quoted)} cotou", summary(quoted, moves, move), kind: 'confirmed')
  end

  # Whoever asked for the quote passed the number of this person.
  def taken_over(quoted, detail)
    call_caio(quoted, "Continua a mudança de #{LL.display_name(quoted)}", detail, kind: 'confirmed')
  end

  def ask_team(why, quoted)
    found = "Número informado: conversa de #{LL.display_name(quoted)}." if quoted
    call_caio(quoted, "Diz que #{who} já fez o orçamento. Precisa conferir", [WHY.fetch(why), found].compact.join(' '))
  end

  def not_found(quoted, moves, move)
    detail = 'O número que a pessoa passou não aparece em nenhum atendimento.'
    detail += " Pode ser #{summary(quoted, moves, move, lead: LL.display_name(quoted))}" if quoted
    call_caio(quoted, "Diz que #{who} já fez o orçamento, mas não achei", detail)
  end

  def denied(other)
    call_caio(other, "Escreveu que não conhece ou não autorizou #{other ? LL.display_name(other) : 'a outra pessoa'}",
              'O vínculo entre os dois ficou em dúvida até a equipe conferir. A Isabela não conta mais nada.')
  end

  # In the conversation of who asked for secrecy, when somebody was already linked.
  def reserved(others)
    names = others.map { |other| LL.display_name(other) }.join(' e ')
    call_caio(others.first, 'Pediu sigilo, e outra pessoa já falava desta mudança',
              "Vínculo com #{names} em dúvida. A Isabela não conta mais nada. Para liberar, tire a marca no cartão Mesma mudança.",
              kind: "sigilo:#{Time.current.to_i}")
  end

  # Who is who, which move, the last quote and what is missing.
  def summary(quoted, moves, move, lead: "#{LL.display_name(quoted)} fez o orçamento")
    price = move.price && "último orçamento #{RottaHub::FreightTotal.brl(move.price)}" \
                          "#{" em #{move.quoted_at.in_time_zone(RottaPickup::TIME_ZONE).strftime('%d/%m')}" if move.quoted_at}"
    parts = [lead, move.route, move.date_text.present? ? "coleta #{move.date_text}" : nil,
             price || 'orçamento ainda sem valor', moves.stage]
    lacking = self.class.lacking(move)
    "#{parts.compact_blank.join(' · ')}.#{" Falta: #{lacking.join(', ')}." if lacking.any?}"
  end

  def self.lacking(move)
    profile = move.profile.to_h
    [
      ('dia da coleta' if move.date_text.blank? || (move.days.empty? && move.ranges.empty?)),
      ('endereço de coleta' if profile['origin_address'].blank?),
      ('endereço de entrega' if profile['destination_address'].blank?),
      ('contrato' unless move.contract == 'signed')
    ].compact
  end

  private

  # "a esposa (Ana)": said by the client, never worked out from a name.
  def who(quoted = nil)
    name = quoted ? LL.first_name(quoted) : @name[/\p{L}[\p{L} '-]*/].to_s.squish
    kin = LL.kinship(@relation)
    return [kin, name.present? ? "(#{name})" : nil].compact.join(' ') if kin

    name.presence || 'outra pessoa'
  end

  def call_caio(other, reason, detail, kind: 'ask')
    from = message
    return unless from
    return unless Rotta::LinkedQuotes::Store.warn_once!(@conversation.contact, "#{other&.id || 'ninguem'}:#{kind}") || waiting_for_this?

    outcome = Rotta::AutomaticLabels::CaioDecision::Outcome.new(
      apply: true, category: CATEGORY, reason: reason, detail: detail, source: 'regra', confidence: 1.0, excerpt: words_of(from)
    )
    Rotta::AutomaticLabels::Processor.new(from).call_caio(outcome, LOG_KEY)
  rescue StandardError => e
    Rails.logger.error("[rotta] vinculo: aviso ao Caio conversation=#{@conversation.display_id} #{e.class} #{e.message.first(160)}")
  end

  # What the client answered. A file, or an answer to one, brings the raw payload
  # of WhatsApp instead of words: nothing is better than code on the screen.
  def words_of(message)
    text = message.content.to_s.split('**Reply:**').last.to_s.squish
    text.first(240) unless text.match?(/\A[>\s]*[{\[]|mmg\.whatsapp\.net/)
  end

  # Still waiting because of this: only the words of the reason change.
  def waiting_for_this?
    person = Rotta::PersonNeeded.new(@conversation)
    person.pending? && person.info['category'] == CATEGORY
  end

  def message
    return if @conversation.nil?

    scope = @conversation.messages.where(message_type: :incoming, private: false)
    (scope.find_by(source_id: @source_id) if @source_id.present?) || scope.reorder(id: :desc).first
  end
end
