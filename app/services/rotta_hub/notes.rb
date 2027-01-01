# Turns a trail change into short activity lines in the client's latest
# conversation ("Contrato assinado pelo cliente"). Activity messages are the
# audit lane of the timeline: they are never sent to WhatsApp, never reach the
# account webhooks (n8n) and do not move the conversation in the inbox.
module RottaHub
  class Notes
    DOCS = {
      'contract' => { label: 'Contrato', feminine: false, signers: %w[customer] },
      'service_order' => { label: 'Ordem de serviço', feminine: true, signers: %w[driver] },
      'inventory' => { label: 'Inventário', feminine: false, signers: %w[customer driver] }
    }.freeze
    ROLES = { 'customer' => 'cliente', 'driver' => 'motorista' }.freeze
    CLOSED_STATES = %w[expired refused canceled failed].freeze
    NEW_FREIGHT_WINDOW = 2.days
    RECENT_CONVERSATIONS = 5
    # A document the hub just sent can reach the chat already opened (viewed)
    # or still being sent; it is the same "sent" moment for the timeline.
    SENT_STATES = %w[sent viewed sending].freeze

    attr_reader :conversation

    def initialize(contact, previous, current)
      @contact = contact
      @previous = previous
      @current = current
    end

    # Writes the activity lines and returns the events, so the caller can also
    # show them as a pop-up on every open dashboard.
    def create!
      events = collect_events
      return [] if events.empty?

      @conversation = target_conversation
      events.each { |event| write(@conversation, event) } if @conversation
      events
    end

    private

    # Archived conversations stay untouched: any new message there would
    # resolve them again through the archive callbacks on Message.
    def target_conversation
      @contact.conversations.order(last_activity_at: :desc).limit(RECENT_CONVERSATIONS).find do |conversation|
        !conversation.rotta_archived?
      end
    end

    # The trail is already saved when the notes run, so a refused note (for
    # example the message flood guard) is logged instead of failing the sync.
    def write(conversation, event)
      conversation.messages.create!(
        account_id: conversation.account_id,
        inbox_id: conversation.inbox_id,
        message_type: :activity,
        content: "Hub Rotta · #{event[:text]}",
        content_attributes: { rotta_hub: event[:meta] }
      )
    rescue ActiveRecord::ActiveRecordError => e
      Rails.logger.warn("[rotta_hub] note skipped for conversation #{conversation.id}: #{e.message}")
    end

    def collect_events
      old_freights = Array(@previous['freights']).index_by { |freight| freight['id'] }
      freights = Array(@current['freights'])
      freights.flat_map do |freight|
        old = old_freights[freight['id']] || (recent?(freight) ? {} : nil)
        next [] unless old

        moved = cancellation_events(freight, old)
        next moved if moved.any? || Cancellation.canceled?(freight)

        payment_events(freight, old) + DOCS.keys.filter_map do |type|
          event = transition(type, old.dig('docs', type).to_h, freight.dig('docs', type).to_h)
          next unless event

          suffix = freights.size > 1 ? " · frete #{freight['code']}" : ''
          {
            text: "#{event[:text]}#{suffix}",
            meta: {
              'kind' => event[:kind], 'doc' => type, 'state' => freight.dig('docs', type, 'state'),
              'freight_id' => freight['id'], 'freight_code' => freight['code']
            }.merge(document_facts(freight.dig('docs', type)))
          }
        end + driver_events(freight, old)
      end
    end

    # "Cliente desistiu" says it all: its documents canceled on the way do not
    # get a line each.
    def cancellation_events(freight, old)
      now, before = [freight, old].map { |item| Cancellation.canceled?(item) }
      return [] if now == before

      data = freight['cancellation'].to_h
      text = now ? ['Cliente desistiu', Cancellation.reason(freight), Cancellation.money(freight)].compact.join(' · ') : 'Frete reativado: a mudança voltou'
      [{ text: text, meta: { 'kind' => now ? 'move_canceled' : 'move_reactivated', 'doc' => 'move', 'state' => now ? 'canceled' : 'reactivated',
                             'by' => data['by'], 'freight_id' => freight['id'], 'freight_code' => freight['code'] }.compact }]
    end

    # What the card of the timeline shows besides the title: who signed, who is
    # missing and until when. Never a phone.
    def document_facts(doc)
      {
        'envelope_id' => doc['envelope_id'], 'deadline_at' => doc['deadline_at'], 'outside' => doc['outside'].presence,
        'signers' => Array(doc['signers']).map { |signer| signer.slice('role', 'status', 'signed_at') }.presence
      }.compact
    end

    # The service order went to another number: another driver, or the right
    # contact of the same one. The chat only knows the number.
    def driver_events(freight, old)
      before, now = [old, freight].map { |item| driver_key(item) }
      return [] if before.blank? || now.blank? || before == now

      [{ text: 'Motorista atualizado: a ordem de serviço foi para outro número',
         meta: { 'kind' => 'driver_changed', 'doc' => 'driver', 'state' => 'driver',
                 'freight_id' => freight['id'], 'freight_code' => freight['code'] } }]
    end

    def driver_key(freight)
      signer = Array(freight.dig('docs', 'service_order', 'signers')).find { |item| item['role'] == 'driver' }
      signer.to_h['phone'].to_s.gsub(/\D/, '').last(8)
    end

    # "Sinal pago · R$ 1.100,00 · comprovante lido pela IA". Freights stored
    # before the chat knew the payments have nothing to compare with.
    def payment_events(freight, old)
      old_stages = Array(old.dig('payments', 'stages')).index_by { |stage| stage['key'] }
      return [] if old_stages.empty?

      total_events(freight, old) + Array(freight.dig('payments', 'stages')).filter_map do |stage|
        before = old_stages[stage['key']]
        next if before.nil? || before['paid'] == stage['paid']

        { text: payment_text(freight, stage),
          meta: { 'kind' => stage['paid'] ? 'payment_paid' : 'payment_reopened', 'doc' => 'payment', 'stage' => stage['key'],
                  'state' => stage['paid'] ? 'paid' : 'reopened', 'amount' => stage['amount'],
                  'freight_id' => freight['id'], 'freight_code' => freight['code'] } }
      end
    end

    # "Valor do frete mudou: de R$ 4.000,00 para R$ 4.400,00"
    def total_events(freight, old)
      before = old.dig('payments', 'total').to_f
      now = freight.dig('payments', 'total').to_f
      return [] unless before.positive? && now.positive? && (before - now).abs >= 0.01

      [{ text: "Valor do frete mudou: de #{brl(before)} para #{brl(now)}",
         meta: { 'kind' => 'payment_total', 'doc' => 'payment', 'state' => 'total', 'from' => before, 'amount' => now,
                 'freight_id' => freight['id'], 'freight_code' => freight['code'] } }]
    end

    PAYMENT_NAMES = { 'sinal' => 'Sinal pago', 'coleta' => 'Parcela da coleta paga', 'entrega' => 'Parcela da entrega paga' }.freeze
    PAYMENT_SOURCES = { 'comprovante' => 'comprovante lido pela IA', 'equipe_texto' => 'a equipe agradeceu na conversa',
                        'equipe_disse' => 'a equipe confirmou na conversa' }.freeze

    def payment_text(freight, stage)
      return "#{Payments::NAMES[stage['key']]} voltou para pendente" unless stage['paid']

      source = Payments.value_for(@contact)&.dig('freights', freight['id'], 'stages', stage['key'], 'source').to_h
      how = PAYMENT_SOURCES[source['kind']] || (source['by'] ? "marcado por #{source['by']}" : 'marcado pela equipe')
      "#{PAYMENT_NAMES[stage['key']]} · #{brl(stage['amount'])} · #{how}"
    end

    def brl(value)
      whole, decimals = format('%.2f', value.to_f).split('.')
      "R$ #{whole.reverse.scan(/\d{1,3}/).join('.').reverse},#{decimals}"
    end

    # A freight created moments ago is new for the chat too: its first
    # document send deserves a line.
    def recent?(freight)
      created_at = Time.zone.parse(freight['created_at'].to_s)
      created_at.present? && created_at > NEW_FREIGHT_WINDOW.ago
    rescue ArgumentError
      false
    end

    def transition(type, old_doc, new_doc)
      old_state = old_doc['state'] || 'missing'
      new_state = new_doc['state'] || 'missing'
      new_envelope = old_doc['envelope_id'] != new_doc['envelope_id']
      return if old_state == new_state && !new_envelope && new_state != 'partial'

      return reopened_event(type) if old_doc['outside'].present? && new_doc['outside'].blank? && !new_envelope && new_state != 'archived'

      case new_state
      when 'signed' then signed_event(type, old_state, new_doc['outside'])
      when 'partial' then partial_event(type, old_doc, new_doc)
      when *SENT_STATES then sent_event(type, old_state, old_doc, new_envelope)
      when *CLOSED_STATES then closed_event(type, new_state, new_doc)
      end
    end

    def signed_event(type, old_state, outside)
      return if old_state == 'signed'
      return outside_event(type, outside) if outside.present?

      who = DOCS[type][:signers].map { |role| "pelo #{ROLES[role]}" }.join(' e ')
      { kind: 'signed', text: "#{label(type)} #{gendered(type, 'assinado')} #{who}" }
    end

    def outside_event(type, outside)
      by = ", marcado por #{outside['by']}" if outside['by'].present?
      { kind: 'signed', text: "#{label(type)} assinado pelo cliente fora da ClickSign (#{OutsideSignature::WAYS[outside['way']] || 'outro jeito'})#{by}" }
    end

    # Somebody took back the mark of a contract signed outside ClickSign.
    def reopened_event(type)
      { kind: 'signature_reopened', text: "#{label(type)} voltou a esperar a assinatura" }
    end

    def partial_event(type, old_doc, new_doc)
      signed_now = signer_roles(new_doc, 'signed') - signer_roles(old_doc, 'signed')
      return if signed_now.empty?

      missing = DOCS[type][:signers] - signer_roles(new_doc, 'signed')
      text = "#{label(type)}: #{signed_now.map { |role| ROLES[role] }.join(' e ')} assinou"
      text += ", falta o #{missing.map { |role| ROLES[role] }.join(' e o ')}" if missing.any?
      { kind: 'signer_signed', text: text }
    end

    def sent_event(type, old_state, old_doc, new_envelope)
      return if %w[sending sent viewed partial].include?(old_state) && !new_envelope

      verb = old_doc['envelope_id'].present? && new_envelope ? 'reenviado' : 'enviado'
      { kind: 'sent', text: "#{label(type)} #{gendered(type, verb)} para assinatura" }
    end

    def closed_event(type, state, new_doc)
      text = case state
             when 'expired' then "#{label(type)} expirou sem assinatura"
             when 'refused'
               refused_by = signer_roles(new_doc, 'refused').map { |role| ROLES[role] }.first
               "#{label(type)} #{gendered(type, 'recusado')}#{" pelo #{refused_by}" if refused_by}"
             when 'canceled' then "#{label(type)} #{gendered(type, 'cancelado')}"
             else "Falha ao enviar #{gendered(type, 'o')} #{label(type).downcase}"
             end
      { kind: state, text: text }
    end

    def signer_roles(doc, status)
      Array(doc['signers']).select { |signer| signer['status'] == status }.map { |signer| signer['role'] }
    end

    def label(type)
      DOCS[type][:label]
    end

    def gendered(type, word)
      return word unless DOCS[type][:feminine]

      word == 'o' ? 'a' : word.sub(/o\z/, 'a')
    end
  end
end
