# "Cliente desistiu". The hub keeps the decision on the freight
# (hub-completo: app/domain/cancellation.ts); it arrives with the trail, whoever
# decided it, in the chat or in the hub. Here the conversation follows: it
# leaves Clientes Fechados (and so the charges and the calendar) and goes to
# Arquivados. "Reativar frete" puts back the labels it had.
module RottaHub
  class Cancellation
    STATUS = 'canceled'.freeze
    KEY = 'rotta_canceled_freight'.freeze
    ARCHIVED = %w[arquivado arquivados].freeze
    # Putting it back would call Caio as if the client had just asked for him.
    NOT_RESTORED = %w[caio-atencao].freeze
    CONVERSATIONS = 5
    REASONS = {
      'desistiu' => 'desistiu da mudança', 'outra_empresa' => 'fechou com outra empresa', 'preco' => 'achou caro',
      'data' => 'a data não deu certo', 'sem_resposta' => 'parou de responder', 'empresa' => 'a empresa não vai conseguir atender', 'outro' => 'outro motivo'
    }.freeze

    def self.canceled?(freight)
      freight.to_h['status'] == STATUS
    end

    def self.live(freights)
      Array(freights).reject { |freight| canceled?(freight) }
    end

    def self.reason(freight)
      data = freight.to_h['cancellation'].to_h
      [REASONS.fetch(data['reason'], REASONS['outro']), data['detail'].presence].compact.join(': ')
    end

    # nil when nothing had been paid.
    def self.money(freight)
      data = freight.to_h['cancellation'].to_h
      amount = brl(data['amount'])
      return "#{amount} fica com a empresa" if data['money'] == 'keep'
      return unless data['money'] == 'refund'

      data['refunded_on'] ? "#{amount} já devolvido" : "falta devolver #{amount}"
    end

    def self.brl(value)
      whole, decimals = format('%.2f', value.to_f).split('.')
      "R$ #{whole.reverse.scan(/\d{1,3}/).join('.').reverse},#{decimals}"
    end
    private_class_method :brl

    def initialize(contact, previous, freights)
      @contact = contact
      @before = Array(previous&.dig('freights')).index_by { |freight| freight['id'] }
      @freights = freights
    end

    # Before the notes: an archived conversation gets none.
    def reactivate!
      @freights.each do |freight|
        old = @before[freight['id']]
        put_back(freight) if old && self.class.canceled?(old) && !self.class.canceled?(freight)
      end
    end

    # After the notes, for the same reason.
    def cancel!
      @freights.each do |freight|
        old = @before[freight['id']]
        take_off(freight) if old && self.class.canceled?(freight) && !self.class.canceled?(old)
      end
    end

    private

    # Another move of the same client goes on: the labels are about that one.
    def another_move?(freight)
      @freights.any? do |item|
        item['id'] != freight['id'] && item['status'] == 'active' && ClosedLabel::MADE_STATES.include?(item.dig('docs', 'contract', 'state'))
      end
    end

    def take_off(freight)
      return if another_move?(freight)

      conversation = conversations.find { |item| item.label_list.include?(RottaPickup::CLOSED_LABEL) } ||
                     conversations.find { |item| !item.rotta_archived? }
      return if conversation.nil?

      conversation.with_lock do
        before = conversation.label_list.to_a
        after = freight.dig('cancellation', 'archive') == false ? before - [RottaPickup::CLOSED_LABEL] : [archived_title]
        next if before == after

        attributes = conversation.additional_attributes.to_h.deep_dup
        attributes[KEY] = { 'id' => freight['id'], 'labels' => before, 'at' => Time.current.iso8601 }
        conversation.additional_attributes = attributes
        conversation.update_labels(after)
      end
      schedule_changed(conversation)
    end

    def put_back(freight)
      conversation = conversations.find { |item| item.additional_attributes.to_h.dig(KEY, 'id') == freight['id'] }
      return if conversation.nil?

      conversation.with_lock do
        attributes = conversation.additional_attributes.to_h.deep_dup
        saved = attributes.delete(KEY)
        labels = saved['labels'].reject { |label| NOT_RESTORED.include?(canonical(label)) }
        current = conversation.label_list.to_a
        # Labels somebody put afterwards stay.
        kept = current.reject { |label| ARCHIVED.include?(canonical(label)) }
        conversation.additional_attributes = attributes
        conversation.rotta_pickup_confirmed = true
        conversation.update_labels(labels | kept)
      ensure
        conversation.rotta_pickup_confirmed = false
      end
      schedule_changed(conversation)
    end

    def conversations
      @conversations ||= @contact.conversations.joins(:inbox).where.not(inboxes: { channel_type: 'Channel::Email' })
                                 .order(last_activity_at: :desc).limit(CONVERSATIONS).to_a
    end

    def archived_title
      titles = @contact.account.labels.pluck(:title)
      titles.find { |title| ARCHIVED.include?(canonical(title)) } || raise('Etiqueta arquivados não encontrada.')
    end

    def canonical(label)
      Rotta::AutoProfileJob.canonical(label)
    end

    def schedule_changed(conversation)
      conversation.reload.rotta_pickup&.broadcast_schedule_change
    end
  end
end
