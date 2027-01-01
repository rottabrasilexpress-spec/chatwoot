# What the assistant (Isabela) has to know about the documents, payments and
# dates of a client before answering: the same facts the team reads in the
# conversation as small notes ("Contrato expirou sem assinatura"). The notes are
# activity lines, which never reach the assistant.
#
# It goes with every answer (rotta_hub/closing_gaps), so it is short and never
# breaks the service: any failure returns an empty text.
module RottaHub
  class ClientSituation
    ZONE = 'America/Sao_Paulo'.freeze
    DOCS = { 'contract' => 'Contrato', 'inventory' => 'Inventário', 'service_order' => 'Ordem de serviço' }.freeze
    ROLES = { 'customer' => 'o cliente', 'driver' => 'o motorista' }.freeze
    STAGES = { 'sinal' => 'sinal', 'coleta' => 'parcela da coleta', 'entrega' => 'parcela da entrega' }.freeze
    # The service order is between the company and the driver.
    CLIENT_DOCS = %w[contract inventory].freeze
    NOTE_PREFIXES = ['Hub Rotta · ', 'Calendário · '].freeze
    MAX_NOTES = 6
    NOTES_WINDOW = 60.days
    MAX_FREIGHTS = 2

    HOW_TO = 'Como usar: isto é o que a empresa sabe agora. Quando o cliente perguntar ou falar de contrato, assinatura, ' \
             'inventário, pagamento ou data, responda com base nisto, em palavras simples, sem dizer "sistema", "hub" nem "arquivado". ' \
             'Não puxe o assunto sozinha sem motivo. Contrato expirado: explique que o prazo para assinar acabou e que a equipe ' \
             'precisa mandar de novo; não invente link nem horário. Cancelado ou sendo refeito: o anterior não vale mais, o cliente ' \
             'não deve assinar aquele e a equipe manda outro. Falta assinar: diga que o documento chegou no WhatsApp dele ' \
             'pela ClickSign e que é só abrir e assinar. Pagamento a conferir: não confirme que caiu. Datas são previsão: nunca ' \
             'prometa nem garanta. Motorista: diga no máximo que já está definido; nunca passe nome, telefone, placa nem quanto ele ' \
             'recebe. A situação de cada documento, parcela e data vale mais que os acontecimentos, que contam como se chegou nela. ' \
             'O que não está aqui, não afirme: confirme com a equipe.'.freeze

    # Each line of the timeline in words the assistant may repeat; nil leaves it
    # out. The rest of the texts go as they were written.
    REWRITES = [
      [/\ANovo transporte começado/, 'O cliente começou um novo transporte com a empresa'],
      [/\ANovo transporte desfeito/, nil],
      [/\ACliente desistiu/, nil],
      [/\AFrete reativado/, 'O cliente voltou atrás e a mudança dele está valendo de novo'],
      [/\ADocumentos arquivados/, 'A equipe está refazendo os documentos; os anteriores não valem mais'],
      [/\AMotorista atualizado/, 'A equipe atualizou o motorista deste transporte (assunto interno)'],
      [/\A(.+) a conferir/, '%s: a equipe ainda vai conferir se o pagamento caiu'],
      [/\A((?:Falha ao enviar a o|O)rdem de serviço.*)/, '%s (assunto interno entre a empresa e o motorista, não comente)']
    ].freeze

    def initialize(conversation)
      @conversation = conversation
      @contact = conversation&.contact
    end

    def text
      return '' if @contact.nil?

      lines = canceled_lines + move_lines + no_contract_lines + freights.flat_map { |freight| freight_lines(freight) } + note_lines
      return '' if lines.empty?

      "SITUAÇÃO ATUAL DO CLIENTE NA EMPRESA (dados oficiais, #{day(Time.current)}):\n#{lines.map { |line| "- #{line}" }.join("\n")}\n#{HOW_TO}"
    rescue StandardError => e
      Rails.logger.warn("[rotta] situacao do cliente conversation=#{@conversation&.display_id}: #{e.class}")
      ''
    end

    private

    # What was decided about the money is the team's to say, not the assistant's.
    def canceled_lines
      list = Array(TrailStore.value_for(@contact).to_h['freights']).select { |freight| Cancellation.canceled?(freight) }
      list.last(MAX_FREIGHTS).map do |freight|
        data = freight['cancellation'].to_h
        money = data['amount'].to_f.positive? ? ' Sobre o valor que ele já pagou, não diga o que vai acontecer: a equipe responde.' : ''
        "A mudança #{freight['code']} foi cancelada#{on(data['at'])} (#{Cancellation.reason(freight)}). O contrato dela não vale mais: " \
          "não cobre, não peça assinatura e não fale das datas dela.#{money} Se ele quiser voltar atrás ou mudar de novo, receba bem e avise a equipe."
      end
    end

    # Said before anything else: she told a client without contract that his
    # pickup was "prevista para amanhã" (28/12/2026).
    def no_contract_lines
      state = ContractState.new(@conversation)
      return [] if state.made? || !state.quoted?

      line = 'NÃO CONSTA CONTRATO FEITO para esta mudança. NADA está agendado: o dia que o cliente falou é só o dia que ele quer. ' \
             'Nunca diga que a coleta está prevista, marcada ou confirmada, nem "está tudo certo", "está tudo fechado" ou "é só aguardar". ' \
             'Se ele perguntar da data, diga que ela só fica reservada depois do contrato assinado. ' \
             'Se ele disser que já recebeu ou assinou o contrato, não negue: diga que vai conferir com a equipe.'
      line += " Ele já mandou os dados em #{day(state.data_sent_at)} e está esperando o contrato: trate como urgente e avise a equipe." if state.waiting?
      [line]
    end

    # The same person moving again: the older freight below is another move.
    def move_lines
      move = NewMove.current(@contact)
      freight = move && freights.find { |item| item['id'] == move['freight_id'] }
      return [] unless freight

      ["O cliente está fazendo o #{freight['number'] || 2}º transporte com a empresa (código #{freight['code']}). O anterior é outra mudança: " \
       'não misture endereço, itens, valor, data nem documento de um com o outro.']
    end

    # A freight made twice leaves an old contract without signature behind: once
    # one is signed, the unsigned ones created before it say nothing.
    def freights
      @freights ||= begin
        list = Array(TrailStore.value_for(@contact).to_h['freights'])
               .reject { |freight| freight['status'].to_s.match?(/cancel/i) }.sort_by { |freight| freight['created_at'].to_s }
        signed = list.rindex { |freight| freight.dig('docs', 'contract', 'state') == 'signed' }
        list = list.select.with_index { |freight, i| i >= signed || freight.dig('docs', 'contract', 'state') == 'signed' } if signed
        list.last(MAX_FREIGHTS).reverse
      end
    end

    def freight_lines(freight)
      docs = CLIENT_DOCS.filter_map { |type| document_line(type, freight.dig('docs', type).to_h) }
      [*docs, payment_line(freight), date_line(freight), driver_line(freight)].compact.map { |line| "#{prefix_for(freight)}#{line}" }
    end

    def prefix_for(freight)
      freight && freights.size > 1 ? "Mudança #{freight['code']} · " : ''
    end

    def document_line(type, doc)
      state = document_state(doc)
      "#{DOCS[type]}: #{state}." if state
    end

    def document_state(doc)
      case doc['state']
      when 'signed' then doc['outside'].present? ? "assinado pelo cliente fora da ClickSign#{on(doc['done_at'])}, já conferido pela equipe" : "assinado por todos#{on(doc['done_at'])}"
      when 'partial' then partial_state(doc)
      when 'sent', 'sending' then "enviado#{on(doc['sent_at'])} e ainda sem a assinatura do cliente#{deadline(doc)}"
      when 'viewed' then "enviado#{on(doc['sent_at'])}; o link já foi aberto, mas ainda falta a assinatura do cliente#{deadline(doc)}"
      when 'expired' then "expirou sem assinatura#{on(doc['deadline_at'])} (tinha sido enviado#{on(doc['sent_at'])}); a equipe precisa reenviar"
      when 'refused' then "a assinatura foi recusada#{refused_by(doc)}; a equipe precisa resolver"
      when 'canceled' then 'foi cancelado pela equipe; ainda não há outro valendo'
      when 'failed' then 'o envio falhou; a equipe precisa reenviar'
      when 'archived' then 'o anterior não vale mais; a equipe está refazendo'
      end
    end

    def refused_by(doc)
      signer = Array(doc['signers']).find { |item| item['status'] == 'refused' }
      ROLES[signer.to_h['role']] ? " p#{ROLES[signer['role']].sub(/\Ao /, 'elo ')}" : ''
    end

    def partial_state(doc)
      signed, waiting = Array(doc['signers']).partition { |signer| signer['status'] == 'signed' }
                                             .map { |group| group.filter_map { |signer| ROLES[signer['role']] }.uniq }
      return "assinado em parte#{deadline(doc)}" if signed.empty? || waiting.empty?

      "já assinado #{signed.map { |who| "p#{who.sub(/\Ao /, 'elo ')}" }.join(' e ')}; falta #{waiting.join(' e ')}#{deadline(doc)}"
    end

    def payment_line(freight)
      stages = Array(freight.dig('payments', 'stages')).select { |stage| stage['amount'].to_f.positive? && STAGES.key?(stage['key']) }
      return if stages.empty?

      # Adjustments, partial amounts and doubts live only in the chat.
      saved = Payments.value_for(@contact).to_h.dig('freights', freight['id'], 'stages').to_h
      dues = stages.map { |stage| [stage['amount'].to_f + saved.dig(stage['key'], 'adjust', 'amount').to_f, 0].max }
      parts = stages.zip(dues).map { |stage, due| "#{STAGES[stage['key']]} #{brl(due)} (#{stage_state(stage, saved[stage['key']].to_h)})" }
      "Pagamentos: #{parts.join('; ')}. Valor total: #{brl(dues.sum)}."
    end

    def stage_state(stage, saved)
      return "pagamento recebido#{on(saved['paid_at'] || stage['paid_at'])}" if stage['paid']

      partial = saved['received'].to_f
      state = partial.positive? ? "em aberto, já entraram #{brl(partial)}" : 'em aberto'
      saved['review'] ? "#{state}; há um pagamento que a equipe ainda vai conferir" : state
    end

    # The days of the calendar win over the contract's: people agree on another
    # day by message and the contract stays as it was signed.
    def date_line(freight)
      agreed = calendar_dates(freight)
      dates = { 'coleta' => 'collection_date', 'entrega' => 'delivery_date' }.filter_map do |name, field|
        current = plain_day(agreed[field]) || plain_day(freight[field])
        signed = plain_day(freight[field])
        "#{name} em #{current}#{" (mudou; no contrato estava #{signed})" if signed && signed != current}" if current
      end
      "Datas previstas: #{dates.join(' e ')}." if dates.any?
    end

    def calendar_dates(freight)
      pickup = NewMove.pickup(@conversation)
      return {} unless pickup && about?(pickup, freight)

      Rotta::Calendar::FreightDates.shown(@contact, freight, pickup)
    end

    # A pickup moved far from the contract's day matches no freight any more: it
    # is still this one when there is no other and it was changed after it began.
    def about?(pickup, freight)
      found = Rotta::Calendar::FreightDates.find(@contact, pickup)
      return found['id'] == freight['id'] if found

      freights.one? && pickup.updated_at.present? && pickup.updated_at > Time.zone.parse(freight['created_at'].to_s)
    rescue ArgumentError, TypeError
      false
    end

    # Only that there is one: who he is stays with the team.
    def driver_line(freight)
      doc = freight.dig('docs', 'service_order').to_h
      return if %w[sending sent viewed signed].exclude?(doc['state'])

      "Motorista: já definido pela equipe#{doc['state'] == 'signed' ? ' e confirmado' : ', falta ele confirmar'} (sem dados dele para o cliente)."
    end

    # The notes the team sees in the conversation, the latest first.
    def note_lines
      notes = NewMove.scope(@conversation.messages, @contact).where(message_type: :activity).where('messages.created_at > ?', NOTES_WINDOW.ago)
                     .where('content LIKE ? OR content LIKE ?', *NOTE_PREFIXES.map { |prefix| "#{prefix}%" })
                     .reorder(created_at: :desc, id: :desc).limit(MAX_NOTES * 2).to_a
      lines = notes.filter_map do |note|
        id = note.content_attributes.to_h.dig('rotta_hub', 'freight_id')
        freight = freights.find { |item| item['id'] == id }
        # About a freight that no longer counts, beside one that does.
        next if id && freight.nil? && freights.any?

        said = plain_note(note.content)
        "Aconteceu em #{day(note.created_at, time: true)}: #{prefix_for(freight)}#{said}" if said
      end
      lines.first(MAX_NOTES)
    end

    # Without the names of the tools, who clicked or how the AI found out.
    def plain_note(content)
      text = NOTE_PREFIXES.reduce(content.to_s.squish) { |value, prefix| value.delete_prefix(prefix) }
      text = text.sub(/ · frete \S+\z/, '').sub(/ · a IA (?:ouviu|leu) .*\z/, '')
                 .sub(/ · (?:marcado|comprovante lido|a equipe) .*\z/, '').sub(/ (?:no hub|pelo ClickSign)\b/, '')
      # A new move that was undone never happened for the client.
      return if text.start_with?('Novo transporte') && NewMove.current(@contact).nil?

      pattern, replacement = REWRITES.find { |rule, _| text.match?(rule) }
      text = replacement && replacement.sub('%s') { text[pattern, 1].to_s } if pattern
      text&.truncate(160)
    end

    def deadline(doc)
      doc['deadline_at'].present? ? " (prazo até #{day(doc['deadline_at'])})" : ''
    end

    def on(value)
      value.present? ? " em #{day(value)}" : ''
    end

    def day(value, time: false)
      return plain_day(value) if value.is_a?(String) && value.length == 10

      moment = value.is_a?(String) ? Time.zone.parse(value) : value
      moment.in_time_zone(ZONE).strftime(time ? '%d/%m às %Hh%M' : '%d/%m/%Y')
    end

    # Dates without an hour must not move to the day before.
    def plain_day(value)
      match = value.to_s.match(/\A(\d{4})-(\d{2})-(\d{2})/)
      "#{match[3]}/#{match[2]}/#{match[1]}" if match
    end

    def brl(value)
      whole, decimals = format('%.2f', value.to_f).split('.')
      "R$ #{whole.reverse.scan(/\d{1,3}/).join('.').reverse},#{decimals}"
    end
  end
end
