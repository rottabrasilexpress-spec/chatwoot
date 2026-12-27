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
    NOTE_PREFIX = 'Hub Rotta · '.freeze
    MAX_NOTES = 6
    NOTES_WINDOW = 60.days
    MAX_FREIGHTS = 2

    HOW_TO = 'Como usar: isto é o que a empresa sabe agora. Quando o cliente perguntar ou falar de contrato, assinatura, ' \
             'inventário, pagamento ou data, responda com base nisto, em palavras simples, sem dizer "sistema" nem "hub". ' \
             'Não puxe o assunto sozinha sem motivo. Contrato expirado: explique que o prazo para assinar acabou e que a equipe ' \
             'precisa mandar de novo; não invente link nem horário. Falta assinar: diga que o documento chegou no WhatsApp dele ' \
             'pela ClickSign e que é só abrir e assinar. O que não está aqui, não afirme: confirme com a equipe.'.freeze

    def initialize(conversation)
      @conversation = conversation
      @contact = conversation&.contact
    end

    def text
      return '' if @contact.nil?

      lines = move_lines + freights.flat_map { |freight| freight_lines(freight) } + note_lines
      return '' if lines.empty?

      "SITUAÇÃO ATUAL DO CLIENTE NA EMPRESA (dados oficiais, #{day(Time.current)}):\n#{lines.map { |line| "- #{line}" }.join("\n")}\n#{HOW_TO}"
    rescue StandardError => e
      Rails.logger.warn("[rotta] situacao do cliente conversation=#{@conversation&.display_id}: #{e.class}")
      ''
    end

    private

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
      prefix = freights.size > 1 ? "Mudança #{freight['code']} · " : ''
      docs = CLIENT_DOCS.filter_map { |type| document_line(type, freight.dig('docs', type).to_h) }
      [*docs, payment_line(freight), date_line(freight)].compact.map { |line| "#{prefix}#{line}" }
    end

    def document_line(type, doc)
      state = document_state(doc)
      "#{DOCS[type]}: #{state}." if state
    end

    def document_state(doc)
      case doc['state']
      when 'signed' then "assinado por todos#{on(doc['done_at'])}"
      when 'partial' then partial_state(doc)
      when 'sent', 'viewed', 'sending' then "enviado#{on(doc['sent_at'])} e ainda sem a assinatura do cliente#{deadline(doc)}"
      when 'expired' then "expirou sem assinatura#{on(doc['deadline_at'])} (tinha sido enviado#{on(doc['sent_at'])}); a equipe precisa reenviar"
      when 'refused' then 'a assinatura foi recusada'
      when 'canceled' then 'foi cancelado pela equipe; ainda não há outro valendo'
      when 'failed' then 'o envio falhou; a equipe precisa reenviar'
      end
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

      parts = stages.map { |stage| "#{STAGES[stage['key']]} #{brl(stage['amount'])} (#{stage['paid'] ? 'pagamento recebido' : 'em aberto'})" }
      "Pagamentos: #{parts.join('; ')}."
    end

    def date_line(freight)
      dates = { 'coleta' => freight['collection_date'], 'entrega' => freight['delivery_date'] }
              .filter_map { |name, value| "#{name} em #{plain_day(value)}" if plain_day(value) }
      "Datas do contrato: #{dates.join(' e ')}." if dates.any?
    end

    # The notes the team sees in the conversation, oldest first.
    def note_lines
      notes = NewMove.scope(@conversation.messages, @contact).where(message_type: :activity).where('messages.created_at > ?', NOTES_WINDOW.ago)
                           .where('content LIKE ?', "#{NOTE_PREFIX}%").reorder(created_at: :desc, id: :desc).limit(MAX_NOTES).to_a.reverse
      notes.map { |note| "Recado de #{day(note.created_at, time: true)}: #{note.content.delete_prefix(NOTE_PREFIX).squish.sub(/ · frete \h+\z/, '').truncate(160)}" }
    end

    def deadline(doc)
      doc['deadline_at'].present? ? " (prazo até #{day(doc['deadline_at'])})" : ''
    end

    def on(value)
      value.present? ? " em #{day(value)}" : ''
    end

    def day(value, time: false)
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
