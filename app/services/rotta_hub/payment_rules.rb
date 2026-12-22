# What a payment is, without any AI: the texts the team sends, how a receipt
# is checked and which parcel an amount settles. The AI only reads; every
# "paid" goes through these rules.
module RottaHub
  module PaymentRules
    module_function

    STAGES = %w[sinal coleta entrega].freeze
    COMPANY_DOCUMENT = '65645298000132'.freeze
    # A Pix app may hide the ends of the number ("**.645.298/0001-**").
    COMPANY_DOCUMENT_CORE = '6452980001'.freeze
    COMPANY_NAME = /rotta\s*bra[sz]il/
    # Below this difference the parcel is settled (cents, a rounded Pix).
    TOLERANCE = 5.0
    TOLERANCE_RATE = 0.01
    # A parcel already paid whose receipt is only now being matched.
    PAID_TOLERANCE_RATE = 0.15
    # The card fee goes on top of the parcel, never to the next one.
    CARD_FEE_RATE = 0.35
    DAYS_BEFORE_CONTRACT = 5

    PAYMENT_TALK = /
      \bpix\b|comprovante|\bpag(?:o|a|os|as|uei|ou|ar|amos|aram|amento|amentos|arei|aria|ando)\b|transfer(?:i|iu|ido|encia|encias|ir)\b|
      deposit(?:ei|ado|o|ar)\b|\bquit(?:ei|ado|ada|ar)\b|\bsinal\b|\bparcela\b|\bboleto\b|\bcai(?:u|ram)\b|\breceb(?:i|emos|ido|ida|imento)\b
    /x
    # Said right after a charge, these also mean "I paid".
    SHORT_ANSWER = /\A(?:ja\s+)?(?:esta\s+)?(?:feito|fiz|enviado|enviei|mandei|pronto|prontinho|ok\s+feito|segue|segue\s+ai|foi|caiu)\b/

    def fold(text)
      I18n.transliterate(text.to_s).downcase.gsub(/\s+/, ' ').strip
    end

    # "R$ 1.234,56" and 1234.56 as a number; nil when there is none.
    def money(value)
      return value.to_f.round(2) if value.is_a?(Numeric)

      raw = value.to_s[/\d[\d.,]*/].to_s.sub(/[.,]\z/, '')
      return if raw.empty?

      raw = raw.delete('.').tr(',', '.') if raw.include?(',')
      raw = raw.delete('.') if raw.match?(/\A\d{1,3}(?:\.\d{3})+\z/)
      Float(raw).round(2)
    rescue ArgumentError
      nil
    end

    def tolerance(amount)
      [TOLERANCE, amount.to_f * TOLERANCE_RATE].max
    end

    def talk?(text)
      folded = fold(text)
      folded.match?(PAYMENT_TALK) || folded.match?(SHORT_ANSWER)
    end

    # Stages a message of the team shows as paid: the thank-you text and the
    # "STATUS DOS PAGAMENTOS" board, both from the hub and from this chat.
    def confirmed_by_team(text)
      folded = fold(text)
      return board(text) if folded.include?('status dos pagamentos')

      sentence = folded[/confirmamos o recebimento[^.!\n]*/]
      return [] unless sentence

      stage = if sentence.match?(/entrega|final|ultima/) then 'entrega'
              elsif sentence.match?(/coleta|segunda/) then 'coleta'
              elsif sentence.match?(/sinal|20\s*%/) then 'sinal'
              end
      stage ? [stage] : []
    end

    def board(text)
      STAGES.each_with_index.filter_map do |stage, index|
        line = text.to_s.lines.find { |item| item.match?(/\A\W*#{index + 1}\s*[ºª°]/) }
        stage if line && line.match?(/\bPAGO\b/) && !line.match?(/PENDENTE|AGUARDANDO/)
      end
    end

    # The whole value of the move on a "STATUS DOS PAGAMENTOS" board.
    def board_total(text)
      folded = fold(text)
      return unless folded.include?('status dos pagamentos')

      money(folded[/valor total[^\d]{0,40}([\d.,]+)/, 1])
    end

    # The team asked for a parcel: a short "feito" after it means a payment.
    def charge?(text)
      folded = fold(text)
      (folded.include?('status dos pagamentos') || folded.include?(COMPANY_DOCUMENT) ||
        folded.include?('65.645.298/0001-32') || folded.include?('infinitepay.io')) && !folded.include?('confirmamos o recebimento')
    end

    # nil when the receipt can settle a parcel on its own; otherwise why a
    # person has to look at it.
    def receipt_problem(receipt, since: nil, now: Time.current)
      return 'nao_comprovante' unless %w[comprovante agendamento].include?(receipt['kind'])
      return 'agendado' if receipt['kind'] == 'agendamento' || receipt['status'] == 'agendado'
      return 'sem_valor' unless receipt['amount'].to_f.positive?

      payee = payee_check(receipt)
      return payee unless payee == 'ok'

      paid_on = parse_time(receipt['paid_on'])
      return 'sem_data' if paid_on.nil?
      return 'data_futura' if paid_on > now + 1.day
      return 'data_antiga' if since && paid_on < since - DAYS_BEFORE_CONTRACT.days

      nil
    end

    def payee_check(receipt)
      digits = receipt['payee_document'].to_s.gsub(/\D/, '')
      return 'ok' if digits.include?(COMPANY_DOCUMENT_CORE) || fold(receipt['payee_name']).match?(COMPANY_NAME)
      return 'sem_recebedor' if receipt['payee_name'].to_s.strip.empty? && digits.empty?

      'outro_recebedor'
    end

    def parse_time(value)
      return if value.to_s.strip.empty?

      # The server runs in UTC; receipts show Brasília time.
      ActiveSupport::TimeZone['America/Sao_Paulo'].parse(value.to_s)
    rescue ArgumentError
      nil
    end

    # Which parcels an amount settles. slots: [{ key:, due:, money:, paid:,
    # closed: }] in order, where money is what receipts already explain, paid
    # what the hub says and closed a parcel the team had shown as paid before
    # this receipt: only its exact amount still belongs to it. Returns
    # [{ key:, amount:, settled: }], or nil when it is more than everything
    # still open.
    def allocate(amount, slots, method: nil)
      amount = amount.to_f.round(2)
      late_receipt = slots.find { |slot| slot[:paid] && slot[:money].zero? && close?(amount, slot[:due], slot[:closed] ? TOLERANCE_RATE : PAID_TOLERANCE_RATE) }
      open = slots.reject { |slot| slot[:paid] }.map { |slot| slot.merge(left: (slot[:due] - slot[:money]).round(2)) }.select { |slot| slot[:left].positive? }
      # A paid parcel without a receipt comes first when the amount is its own.
      exact_open = open.find { |slot| (amount - slot[:left]).abs <= tolerance(slot[:left]) }
      return [settle(late_receipt, amount)] if late_receipt && (exact_open.nil? || slots.index { |slot| slot[:key] == late_receipt[:key] } < slots.index { |slot| slot[:key] == exact_open[:key] })
      return [settle(exact_open, amount)] if exact_open
      return if open.empty?

      together = summed(amount, open)
      return together if together
      return [settle(open.first, amount)] if card_fee?(amount, open.first, method)

      spread(amount, open)
    end

    def close?(amount, due, rate)
      (amount - due).abs <= [TOLERANCE, due * rate].max
    end

    def settle(slot, amount)
      { key: slot[:key], amount: amount.round(2), settled: true }
    end

    def summed(amount, open)
      (2..open.size).each do |count|
        group = open.first(count)
        total = group.sum { |slot| slot[:left] }
        return group.map { |slot| settle(slot, slot[:left]) } if (amount - total).abs <= tolerance(total)
      end
      nil
    end

    def card_fee?(amount, slot, method)
      method == 'cartao' && amount > slot[:left] && amount <= slot[:left] * (1 + CARD_FEE_RATE)
    end

    # Less than the parcel is a part of it; more than it counts for the next.
    def spread(amount, open)
      total = open.sum { |slot| slot[:left] }
      return if amount > total + tolerance(total)

      rest = amount
      open.each_with_object([]) do |slot, list|
        next if rest < 0.01

        part = [rest, slot[:left]].min.round(2)
        rest = (rest - part).round(2)
        list << { key: slot[:key], amount: part, settled: slot[:left] - part <= tolerance(slot[:left]) }
      end
    end
  end
end
