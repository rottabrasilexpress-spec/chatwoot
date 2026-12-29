# What a person does in the client's Financeiro: mark or take off a parcel,
# register a part of it, add or discount a value, change the total of the move, answer a yellow warning and
# mark what was paid to the driver and the crew. The hub is updated first, so
# the chat never shows something the hub does not have.
module RottaHub
  class PaymentDesk
    class Error < StandardError; end

    MAX_REASON = 120

    def initialize(contact, freight_id, user:, client: Client.new)
      @contact = contact
      @payments = Payments.new(contact, freight_id)
      @by = user&.name.presence || 'Equipe'
      @client = client
    end

    def finance
      data = @client.payments(@payments.freight_id)
      { 'freight_id' => @payments.freight_id, 'summary' => @payments.summary, 'costs' => Array(data['costs']),
        'costs_total' => data['costs_total'].to_f, 'costs_paid' => data['costs_paid'].to_f,
        'receipts' => receipts, 'log' => Array(@payments.entry['log']).reverse, 'ambiguous' => Payments.ambiguous?(@contact),
        'pickup' => Rotta::Calendar::FreightDates.pickup_for(@contact, @payments.freight)&.conversation_dates }
    end

    def run(params)
      raise Error, 'O cliente desistiu deste frete. Reative o frete antes de mudar pagamentos.' if Cancellation.canceled?(@payments.freight)

      case params[:op].to_s
      when 'mark' then mark(stage!(params), paid: params[:paid] == true, paid_at: params[:paid_at].presence)
      when 'received' then received(stage!(params), params[:amount])
      when 'adjust' then adjust(stage!(params), params[:amount], params[:reason])
      when 'total' then change_total(params)
      when 'dismiss' then dismiss(stage!(params))
      when 'cost' then @client.set_cost(freight_id: @payments.freight_id, cost: params[:cost].to_s, paid: params[:paid] == true, agent: @by)
      else raise Error, 'Ação inválida.'
      end
      finance
    end

    private

    # The values come first: without the pictures the Financeiro still opens.
    def receipts
      PaymentReceipts.new(@contact, @payments).call
    rescue StandardError => e
      Rails.logger.warn("[rotta_hub] receipts contact=#{@contact.id}: #{e.class} #{e.message.first(100)}")
      {}
    end

    def stage!(params)
      stage = @payments.stages.find { |item| item['key'] == params[:stage].to_s }
      raise Error, 'Este frete ainda não tem parcelas no hub.' if stage.nil?

      stage
    end

    def mark(stage, paid:, paid_at: nil)
      review = stage['review'].to_h
      paid_at = review['at'] if paid && paid_at.nil? && review['message_id']
      @client.set_payment(freight_id: @payments.freight_id, stage: stage['key'], paid: paid, paid_at: paid_at, agent: @by)
      @payments.update! do |entry|
        saved = (entry['stages'] ||= {})[stage['key']] ||= {}
        if paid
          saved.except!('review', 'promise', 'lock', 'noted')
          saved['source'] = { 'kind' => 'equipe', 'by' => @by, 'message_id' => review['message_id'] }.compact
          saved['paid_at'] = paid_at if paid_at
        else
          saved.except!('review', 'source', 'paid_at', 'received', 'noted')
          saved['lock'] = Time.current.iso8601
        end
        Payments.log(entry, stage: stage['key'], kind: paid ? 'pago' : 'desfeito', by: @by, source: paid ? 'equipe' : nil,
                            amount: paid ? stage['due'] : nil, message_id: review['message_id'])
      end
      sync!
    end

    # The total received of this parcel so far; enough of it settles the parcel.
    def received(stage, value)
      amount = PaymentRules.money(value)
      raise Error, 'Informe o valor recebido.' if amount.nil? || amount.negative?
      raise Error, 'O valor é maior que o desta parcela. Marque a parcela como paga e registre o restante na próxima.' if amount > stage['due'] + PaymentRules.tolerance(stage['due'])
      return mark(stage, paid: true) if amount.positive? && stage['due'] - amount <= PaymentRules.tolerance(stage['due'])

      @payments.update! do |entry|
        saved = (entry['stages'] ||= {})[stage['key']] ||= {}
        saved.delete('review')
        amount.zero? ? saved.except!('received', 'noted') : saved.merge!('received' => amount, 'noted' => amount)
        Payments.log(entry, stage: stage['key'], kind: 'parcial', by: @by, amount: amount)
      end
      tell_partial(stage, amount) if amount > stage['received'].to_f
    end

    def tell_partial(stage, amount)
      conversation = @contact.conversations.order(last_activity_at: :desc).limit(5).find { |item| PaymentWatch.follows?(item) }
      PartialNotice.new(conversation, @payments.freight_id).tell!(stage: stage['key'], received: amount, due: stage['due'], by: @by)
    end

    # A discount (negative) or an extra (positive) on one parcel, with its reason.
    def adjust(stage, value, reason)
      amount = value.is_a?(Numeric) ? value.to_f.round(2) : PaymentRules.money(value)
      raise Error, 'Informe o valor do ajuste.' if amount.nil?
      raise Error, 'O desconto não pode ser maior que a parcela.' if stage['amount'] + amount < 0
      raise Error, 'Escreva o motivo do ajuste.' if !amount.zero? && reason.to_s.squish.blank?

      @payments.update! do |entry|
        saved = (entry['stages'] ||= {})[stage['key']] ||= {}
        if amount.zero?
          saved.delete('adjust')
        else
          saved['adjust'] = { 'amount' => amount, 'reason' => reason.to_s.squish.first(MAX_REASON), 'by' => @by, 'at' => Time.current.iso8601 }
        end
        Payments.log(entry, stage: stage['key'], kind: 'ajuste', by: @by, amount: amount, reason: reason.to_s.squish.first(MAX_REASON).presence)
      end
    end

    # Another total for the move. The screen shows how the difference is shared
    # and sends each parcel: what was paid never changes, nothing in the open
    # goes below what already came in, and the sum has to match.
    def change_total(params)
      summary = @payments.summary
      stages = summary['stages']
      raise Error, 'Este frete ainda não tem parcelas no hub.' if stages.empty?
      raise Error, 'Todas as parcelas já foram pagas: não há onde dividir a diferença.' if stages.all? { |stage| stage['paid'] }
      raise Error, 'O valor deste frete mudou agora há pouco. Confira os valores novos e tente de novo.' unless same?(summary['total'], params[:from])

      dues = stages.to_h { |stage| [stage['key'], stage['paid'] ? stage['due'] : params.dig(:amounts, stage['key']).to_f.round(2)] }
      raise Error, 'A soma das parcelas não fecha com o novo total.' unless same?(dues.values.sum, params[:total])

      amounts = stages.to_h { |stage| [stage['key'], open_amount(stage, dues[stage['key']])] }
      save_total(summary, amounts, dues.values.sum.round(2), params[:reason].to_s.squish.first(MAX_REASON).presence)
    end

    # What the hub keeps for this parcel: the adjustments live only in the chat.
    def open_amount(stage, due)
      return stage['amount'] if stage['paid']
      raise Error, "#{stage['name']}: já entraram #{format('R$ %.2f', stage['received']).tr('.', ',')}. O valor não pode ficar abaixo disso." if due < stage['received']

      amount = (due - stage.dig('adjust', 'amount').to_f).round(2)
      raise Error, "#{stage['name']}: o valor precisa ser maior que zero." unless amount.positive? && due.positive?

      amount
    end

    def save_total(summary, amounts, total, reason)
      @client.set_total(freight_id: @payments.freight_id, value: amounts.values.sum.round(2), from: summary['contract_total'],
                        amounts: amounts, agent: @by, reason: reason)
      @payments.update! do |entry|
        settle_total_warnings(entry)
        Payments.log(entry, stage: nil, kind: 'total', by: @by, amount: total, from: summary['total'], reason: reason)
      end
      sync!
    end

    # "The conversation charged another total" was answered by this change.
    def settle_total_warnings(entry)
      (entry['stages'] || {}).each_value do |saved|
        next unless saved.dig('review', 'reason') == 'valor_diferente'

        entry['dismissed'] = (Array(entry['dismissed']) + [saved.dig('review', 'message_id')].compact).last(40)
        saved.delete('review')
      end
    end

    def same?(left, right)
      (left.to_f * 100).round == (right.to_f * 100).round
    end

    def dismiss(stage)
      review = stage['review'].to_h
      @payments.update! do |entry|
        saved = (entry['stages'] ||= {})[stage['key']] ||= {}
        saved.delete('review')
        entry['dismissed'] = (Array(entry['dismissed']) + [review['message_id']].compact).last(40)
        Payments.log(entry, stage: stage['key'], kind: 'descartado', by: @by, message_id: review['message_id'])
      end
    end

    def sync!
      Sync.new(@contact.account, client: @client).sync_contact!(@contact.reload)
    end
  end
end
