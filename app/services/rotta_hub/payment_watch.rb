# Follows the conversation of a closed client and fills the payment timeline
# on its own: thank-you texts and status boards of the team, receipts the
# client sends (read by the AI and checked by PaymentRules) and what both
# sides say about paying.
#
# It marks a parcel as paid only with proof: a finished receipt to the company
# with the right amount, or the team saying the money arrived. "I paid"
# without proof waits, in yellow, for a person. What a person decides wins:
# a parcel taken off by hand is not marked again by older messages.
module RottaHub
  class PaymentWatch
    AGENT = 'IA do chat'.freeze
    LABELS = [RottaPickup::CLOSED_LABEL, RottaPickup::FINISHED_LABEL].freeze
    MESSAGE_LIMIT = 200
    CONTEXT_MESSAGES = 30
    TEXT_LIMIT = 700
    NEW_FILES = 4
    MIN_CONFIDENCE = 0.85
    # A photo is only read as a receipt when payment was being discussed.
    TALK_WINDOW = 3.days
    # Or around the day an open parcel is due, when nobody says a word.
    DUE_WINDOW = 2.days
    # New voice notes listened to in one pass.
    NEW_AUDIOS = 4
    SAME_PAYMENT_WINDOW = 5.days
    AUDIO_WAIT = 1.hour
    SETTLED_AFTER = 12.hours
    PLACEHOLDER = /\A\[(?:audio|voice|image|document|file|video|sticker|ptt)[^\]]*\]\z/i

    def self.follows?(conversation)
      conversation.present? && conversation.label_list.intersect?(LABELS) && !conversation.rotta_archived? &&
        !conversation.inbox.email?
    end

    # receipts_only: the files now, what was written and said on the next pass.
    def initialize(conversation, client: Client.new, reader: PaymentReader.new, receipts_only: false)
      @receipts_only = receipts_only
      @conversation = conversation
      @contact = conversation.contact
      @client = client
      @reader = reader
      @new_reads = {}
      @new_said = {}
    end

    # dry_run reads and decides without saving or marking anything.
    def call(dry_run: false, files: NEW_FILES)
      freight = Payments.current_freight(@contact)
      return { 'status' => 'sem_frete' } unless freight
      return { 'status' => 'tudo_pago', 'freight_id' => freight['id'] } unless Payments.open?(freight)

      @payments = Payments.new(@contact, freight['id'])
      @entry = @payments.entry
      @signed_at = PaymentRules.parse_time(freight.dig('docs', 'contract', 'done_at'))
      @files_left = files
      read_conversation
      decide(ambiguous: Payments.ambiguous?(@contact))
      return report(freight, dry_run: true) if dry_run

      save!
      note_reviews!
      note_partials!
      correct_paid_cards!
      mark_paid!
      report(freight, dry_run: false)
    end

    private

    # ---------- reading ----------

    def messages
      @messages ||= begin
        scope = @conversation.messages.where(private: false, message_type: %i[incoming outgoing])
        scope = scope.where('created_at >= ?', @signed_at - 1.day) if @signed_at
        list = scope.includes(attachments: { file_attachment: :blob }).reorder(id: :desc).limit(MESSAGE_LIMIT).to_a.reverse
        list.reject { |message| message.content_attributes.to_h['deleted'] }
      end
    end

    def text_of(message)
      content = message.content.to_s.strip
      return content if content.present? && !content.match?(PLACEHOLDER)

      Rotta::Calendar::AudioText.of(message)
    end

    def read_conversation
      @facts = []
      @last_talk_at = nil
      after_charge = false
      listen! unless @receipts_only
      messages.each do |message|
        text = text_of(message)
        if message.outgoing?
          stages = PaymentRules.confirmed_by_team(text)
          @facts << { kind: 'team_text', stages: stages, id: message.id, at: message.created_at } if stages.any?
          total = PaymentRules.board_total(text)
          @board = { total: total, id: message.id, at: message.created_at } if total
        end
        charge = message.outgoing? && PaymentRules.charge?(text)
        talk = charge || PaymentRules.talk?(text)
        @last_talk_at = message.created_at if talk
        add_receipts(message, text) if message.incoming?
        relevant << message.id if talk || (after_charge && message.incoming? && text.present?)
        after_charge = charge || (after_charge && message.outgoing?)
      end
      add_said
      @facts.sort_by! { |fact| [fact[:id], fact[:kind] == 'receipt' ? 0 : 1] }
    end

    # "Fiz o Pix agora" is often said, not written. What cannot be heard now is
    # tried again on the next pass (see scanned_until).
    def listen!
      waiting = messages.select { |message| message.id > @entry['scanned_id'].to_i && Rotta::Calendar::AudioText.pending?(message) }
      Rotta::Calendar::AudioText.listen(waiting.last(NEW_AUDIOS)) if waiting.any?
    end

    def relevant
      @relevant ||= []
    end

    def add_receipts(message, text)
      expected = payment_expected?(message)
      message.attachments.each do |attachment|
        # A bank sends the receipt as a PDF: it is always looked at.
        next unless expected || pdf?(attachment)

        reading = reading_of(attachment, text)
        next if reading.nil? || reading['kind'] == 'outro' || reading['kind'] == 'cobranca'

        @facts << { kind: 'receipt', reading: reading, id: message.id, at: message.created_at, unasked: !expected }
      end
    end

    def payment_expected?(message)
      return true if @last_talk_at && message.created_at - @last_talk_at <= TALK_WINDOW

      day = message.created_at.in_time_zone('America/Sao_Paulo').to_date
      due_days.any? { |due| (day - due).abs <= DUE_WINDOW.in_days }
    end

    def due_days
      @due_days ||= @payments.stages.filter_map { |stage| PaymentRules.parse_time(stage['due_date'])&.to_date unless stage['paid'] }
    end

    def pdf?(attachment)
      attachment.file.attached? && ContractDraft.content_type_for(attachment.file.blob.content_type, attachment.file.blob.filename.to_s) == 'application/pdf'
    end

    # Each file is read once; the reading stays in the client's record.
    def reading_of(attachment, caption)
      saved = @entry.dig('read', attachment.id.to_s)
      return saved if saved
      return if !%w[image file].include?(attachment.file_type.to_s) || !attachment.file.attached?

      blob = attachment.file.blob
      type = ContractDraft.content_type_for(blob.content_type, blob.filename.to_s)
      return if type.nil? || blob.byte_size > PaymentReader::MAX_BYTES || caption.to_s.include?('[sticker]')

      # More files than one pass reads: the job comes back for the others.
      return (@unread = true) && nil if @files_left <= 0

      @files_left -= 1
      reading = read_file({ bytes: blob.download, content_type: type, name: blob.filename.to_s, caption: caption })
      return unless reading

      # Only what the timeline shows: nothing about who paid is kept.
      reading = reading.slice('kind', 'amount', 'paid_on', 'payee_name', 'payee_document', 'method', 'status', 'transaction_id')
      reading = reading['kind'] == 'outro' ? reading.slice('kind') : reading.compact
      @new_reads[attachment.id.to_s] = reading.merge('message_id' => attachment.message_id)
    rescue PaymentReader::Error, ActiveStorage::Error => e
      @unread = true
      Rails.logger.warn("[rotta_hub] receipt attachment=#{attachment.id} #{e.class} #{e.message.first(100)}")
      nil
    end

    # The reading is kept for good, so when the first model sees no receipt (or
    # half of one), the other looks before it is saved.
    def read_file(file)
      reading = begin
        @reader.receipt(**file)
      rescue PaymentReader::Error
        nil
      end
      return reading unless half_read?(reading)

      second = @reader.receipt(**file, again: true)
      reading.nil? || !half_read?(second) ? second : reading
    end

    HALF_READ = %w[nao_comprovante sem_valor sem_recebedor sem_data].freeze

    def half_read?(reading)
      return true if reading.nil?

      reading['kind'] != 'cobranca' && HALF_READ.include?(PaymentRules.receipt_problem(reading))
    end

    def add_said
      @entry['said'].to_h.each_value { |event| @facts << said_fact(event) }
      return (@scanned_id = @entry['scanned_id'].to_i) if @receipts_only

      fresh = messages.select { |message| message.id > @entry['scanned_id'].to_i }
      @scanned_id = scanned_until(fresh)
      covered = @facts.select { |fact| fact[:kind] == 'team_text' }.pluck(:id)
      return if (fresh.map(&:id) & (relevant - covered)).empty?

      ids = fresh.map(&:id).to_set - covered
      context = messages.last([CONTEXT_MESSAGES, fresh.size].max.clamp(1, 60)).filter_map do |message|
        text = text_of(message)
        text = '(arquivo)' if text.blank? && message.attachments.any?
        next if text.blank?

        { id: message.id, at: message.created_at.in_time_zone('America/Sao_Paulo').iso8601, from: message.outgoing? ? 'equipe' : 'cliente',
          text: text.squish.first(TEXT_LIMIT), new: ids.include?(message.id) }
      end
      @reader.talk(stages: stage_facts, known: known_facts, messages: context).each do |event|
        next if event['confidence'].to_f < 0.6

        @new_said["#{event['message_id']}:#{event['kind']}"] = event
        @facts << said_fact(event)
      end
    rescue PaymentReader::Error => e
      # The messages stay unread and go again with the next one.
      @scanned_id = @entry['scanned_id'].to_i
      @unread = true
      Rails.logger.warn("[rotta_hub] payment talk conversation=#{@conversation.display_id} #{e.message.first(100)}")
    end

    # A voice note still being transcribed is read on the next pass.
    def scanned_until(fresh)
      waiting = fresh.find { |message| message.created_at > AUDIO_WAIT.ago && Rotta::Calendar::AudioText.pending?(message) }
      @unread = true if waiting
      last = waiting ? fresh.take_while { |message| message.id < waiting.id }.last : fresh.last
      [last&.id.to_i, @entry['scanned_id'].to_i].max
    end

    def said_fact(event)
      { kind: event['kind'], event: event, id: event['message_id'].to_i, at: PaymentRules.parse_time(event['at']) || Time.current }
    end

    def stage_facts
      @payments.stages.map { |stage| { parcela: stage['key'], valor: stage['due'], pago: stage['paid'], vencimento: stage['due_date'] } }
    end

    def known_facts
      @facts.select { |fact| fact[:kind] == 'receipt' }.map do |fact|
        { message_id: fact[:id], comprovante: fact[:reading].slice('kind', 'amount', 'paid_on', 'status') }
      end
    end

    # ---------- deciding ----------

    def decide(ambiguous:)
      @slots = @payments.stages.map do |stage|
        { key: stage['key'], due: stage['due'], money: 0.0, paid: stage['paid'], hub_paid: stage['paid'], closed: false,
          paid_at: PaymentRules.parse_time(stage['paid_at']), proof: [], review: nil, promise: nil }
      end
      @seen = Set.new
      dismissed = Array(@entry['dismissed']).map(&:to_i)
      @other_total = other_total?(dismissed)
      @facts.each do |fact|
        next if dismissed.include?(fact[:id])

        case fact[:kind]
        when 'receipt' then apply_receipt(fact)
        when 'team_text' then apply_team_text(fact)
        when 'equipe_confirmou' then apply_team_word(fact)
        when 'cliente_disse_que_pagou' then apply_client_word(fact)
        when 'promessa' then apply_promise(fact)
        when 'nao_recebido' then apply_not_received(fact)
        end
      end
      ask_review(first_open, @board, 'valor_diferente', amount: @board[:total]) if @other_total && first_open && first_open[:review].nil?
      @slots.each do |item|
        item[:mark] = item[:paid] && !item[:hub_paid] && !locked?(item)
        next unless item[:mark] && ambiguous

        item[:mark] = false
        item[:review] = { 'reason' => 'dois_fretes', 'message_id' => item[:proof].last[:id], 'at' => item[:proof].last[:at].iso8601 }
      end
    end

    # The client was charged over one total and the hub now has another: the
    # contract changed on one side only. A person says which one is right. Once
    # somebody changes the total, what was charged before that no longer counts.
    def other_total?(dismissed)
      return false if @board.nil? || dismissed.include?(@board[:id])

      changed_at = PaymentRules.parse_time(@entry['total_at'])
      return false if changed_at && @board[:at] <= changed_at

      total = @slots.sum { |item| item[:due] }
      (@board[:total] - total).abs > PaymentRules.tolerance(total)
    end

    def slot(key)
      @slots.find { |item| item[:key] == key }
    end

    def first_open
      @slots.find { |item| !item[:paid] }
    end

    def apply_receipt(fact)
      reading = fact[:reading]
      problem = PaymentRules.receipt_problem(reading, since: @signed_at)
      return if %w[nao_comprovante data_antiga].include?(problem)
      # A PDF nobody was waiting for, paid to somebody else: not our business.
      return if problem && fact[:unasked]
      return if repeated?(reading)

      return ask_review(first_open, fact, problem, amount: reading['amount'], payee: problem == 'outro_recebedor' ? reading['payee_name'] : nil) if problem

      close_older(fact)
      proof = fact.merge(source: 'comprovante', paid_on: reading['paid_on'], method: reading['method'])
      amount = not_counted_yet(reading['amount'], proof)
      return if amount.zero?

      parts = PaymentRules.allocate(amount, @slots, method: reading['method'])
      return ask_review(first_open, fact, 'acima_do_total', amount: reading['amount']) if parts.nil?

      # The leftover only exists because the totals differ: nothing is spread.
      parts = parts.select { |part| part[:settled] } if @other_total && parts.any? { |part| part[:settled] }
      parts.each { |part| count(part, proof) }
    end

    def count(part, proof)
      item = slot(part[:key])
      item[:money] = (item[:money] + part[:amount]).round(2)
      item[:proof] << proof.merge(amount: part[:amount])
      settle(item) if part[:settled]
    end

    # The conversation is read again from the start every time. What this same
    # message already settled goes back to its parcel first: the money is never
    # counted twice. Returns what is still to be counted.
    def not_counted_yet(amount, proof)
      left = amount
      @slots.select { |item| item[:hub_paid] }.each do |item|
        part = settled_before(item, proof[:id])
        next if part.nil? || left <= 0

        part = [part, left].min.round(2)
        left = (left - part).round(2)
        # The total went up after this money was counted: what it now covers of
        # the same parcel is still of that parcel, never of the next one.
        grown = [[item[:due] - settled_amount(item), 0].max, left].min.round(2)
        left = (left - grown).round(2)
        count({ key: item[:key], amount: (part + grown).round(2) }, proof)
      end
      left < amount && left <= PaymentRules.tolerance(amount) ? 0.0 : left
    end

    # How much of a paid parcel came from that message; nil when none did.
    def settled_before(item, message_id)
      source = @entry.dig('stages', item[:key], 'source').to_h
      parts = source['parts'] || [source.slice('message_id', 'amount')]
      part = parts.find { |entry| entry['message_id'].to_i == message_id }
      part && (part['amount'] || item[:due]).to_f
    end

    # All that was counted for a paid parcel when it was marked.
    def settled_amount(item)
      source = @entry.dig('stages', item[:key], 'source').to_h
      parts = Array(source['parts']).sum { |part| part['amount'].to_f }
      parts.positive? ? parts.round(2) : (source['amount'] || item[:due]).to_f
    end

    # Paid in the hub well before this receipt arrived.
    def close_older(fact)
      @slots.each { |item| item[:closed] ||= item[:hub_paid] && item[:paid_at].present? && fact[:at] - item[:paid_at] > SETTLED_AFTER }
    end

    # The same receipt sent twice, or forwarded by another person of the house.
    def repeated?(reading)
      id = reading['transaction_id'].to_s.gsub(/[^A-Za-z0-9]/, '').downcase
      key = id.length >= 10 ? id : [reading['amount'], reading['paid_on']].join('|')
      return false if id.length < 10 && !reading['paid_on'].to_s.include?('T')

      !@seen.add?(key)
    end

    def settle(item)
      item[:paid] = true
      item[:review] = nil
      item[:promise] = nil
    end

    # A later parcel confirmed while an earlier one is open: probably paid
    # together, but only a person can tell.
    def apply_team_text(fact)
      fact[:stages].each do |key|
        confirm(slot(key), fact, 'equipe_texto')
        slot(key)&.store(:closed, true)
      end
      last = @slots.index { |item| item[:key] == fact[:stages].last }.to_i
      @slots.first(last).each { |item| ask_review(item, fact, 'anterior_aberta') }
    end

    def confirm(item, fact, source, amount: nil)
      return if item.nil?

      item[:proof] << fact.merge(source: source, amount: amount) if item[:proof].none? { |proof| proof[:source] == 'comprovante' }
      settle(item)
    end

    # "Caiu o Pix de 2.000": the same money as a receipt just read is only an
    # answer to it; new money goes to the open parcels.
    def apply_team_word(fact)
      event = fact[:event]
      return if event['confidence'].to_f < MIN_CONFIDENCE

      amount = event['amount']
      recent = @slots.find do |item|
        item[:proof].any? { |proof| proof[:source] == 'comprovante' && fact[:at] - proof[:at] <= SAME_PAYMENT_WINDOW && (amount.nil? || (proof[:amount].to_f - amount).abs <= PaymentRules.tolerance(amount)) }
      end
      return if recent

      proof = fact.merge(source: 'equipe_disse')
      if amount
        amount = not_counted_yet(amount, proof)
        return if amount.zero?
      elsif @slots.any? { |item| item[:hub_paid] && settled_before(item, fact[:id]) }
        # This is the message that marked a parcel in an earlier reading.
        return
      end

      target = slot(event['stage']) || @slots.find { |item| !item[:paid] && item[:review] } || first_open
      return if target.nil? || target[:paid]
      return confirm(target, fact, 'equipe_disse') unless amount

      parts = PaymentRules.allocate(amount, @slots.reject { |item| item[:paid] })
      return ask_review(target, fact, 'acima_do_total', amount: amount) if parts.nil?

      parts.each { |part| count(part, proof) }
    end

    def apply_client_word(fact)
      item = slot(fact[:event]['stage']) || first_open
      return if item.nil? || item[:paid] || recent_receipt?(fact)

      ask_review(item, fact, 'cliente_disse', amount: fact[:event]['amount'], quote: fact[:event]['quote'])
    end

    # "Segue o comprovante" beside a receipt that was already counted.
    def recent_receipt?(fact)
      @slots.any? { |item| item[:proof].any? { |proof| proof[:source] == 'comprovante' && (fact[:at] - proof[:at]).abs <= 1.hour } }
    end

    def apply_promise(fact)
      item = slot(fact[:event]['stage']) || first_open
      return if item.nil? || item[:paid]

      item[:promise] = { 'text' => fact[:event]['quote'], 'when' => fact[:event]['when'], 'at' => fact[:at].iso8601, 'message_id' => fact[:id] }.compact
    end

    def apply_not_received(fact)
      item = @slots.find { |entry| !entry[:paid] && entry[:review] }
      ask_review(item, fact, 'nao_caiu', quote: fact[:event]['quote']) if item
    end

    def ask_review(item, fact, reason, **extra)
      return if item.nil? || item[:paid]

      item[:review] = { 'reason' => reason, 'message_id' => fact[:id], 'at' => fact[:at].iso8601 }.merge(extra.compact.stringify_keys)
    end

    # Taken off by hand after that message: the person knows better.
    def locked?(item)
      lock = PaymentRules.parse_time(@entry.dig('stages', item[:key], 'lock'))
      lock.present? && item[:proof].map { |proof| proof[:at] }.max.to_i <= lock.to_i
    end

    # ---------- saving ----------

    def save!
      @payments.update! do |entry|
        entry['read'] = entry['read'].to_h.merge(@new_reads)
        entry['said'] = entry['said'].to_h.merge(@new_said)
        entry['scanned_id'] = @scanned_id
        entry['stages'] ||= {}
        @slots.each { |item| save_stage(entry, item) }
      end
    end

    def save_stage(entry, item)
      stage = entry['stages'][item[:key]] ||= {}
      # The parcel was marked or taken off while the messages were being read.
      locked = locked_now?(stage, item)
      review = locked ? nil : item[:review]
      if review && review['message_id'] != stage.dig('review', 'message_id')
        log_review(entry, item, review)
        (@new_reviews ||= []) << [item, review]
      end
      stage['review'] = review
      log_promise(entry, item) if item[:promise] && item[:promise]['message_id'] != stage.dig('promise', 'message_id')
      stage['promise'] = item[:promise]
      partial = item[:paid] ? 0 : item[:money]
      take_back_partial(entry, stage, item)
      if partial.positive? && partial > stage['received'].to_f
        stage['received'] = partial
        Payments.log(entry, stage: item[:key], kind: 'parcial', by: AGENT, amount: partial, message_id: item[:proof].last[:id])
      end
      note_partial(stage, item, partial)
      correct_log(entry, item) if item[:hub_paid] && item[:proof].any? && grew?(stage, item)
      stage['source'] = source_of(item) if (item[:mark] && !locked) || (item[:hub_paid] && item[:proof].any? && (stage['source'].blank? || grew?(stage, item)))
      stage['paid_at'] = paid_at(item) if item[:mark] && !locked
      stage.compact!
      entry['stages'].delete(item[:key]) if stage.empty?
    end

    # A partial the AI had written and that the same receipt, read again, gives to
    # another parcel. What a person registered is never touched.
    def take_back_partial(entry, stage, item)
      return unless stage['received'].to_f.positive?

      last = Array(entry['log']).reverse.find { |line| line['stage'] == item[:key] && line['kind'] == 'parcial' }
      return unless last && last['by'] == AGENT && last['amount'].to_f == stage['received'].to_f

      owners = @slots.select { |other| other[:proof].any? { |proof| proof[:source] == 'comprovante' && proof[:id] == last['message_id'] } }
      return if owners.empty? || owners.include?(item)

      entry['log'].delete(last)
      stage.except!('received', 'noted')
      (@wrong_partials ||= []) << [item[:key], last['amount']]
    end

    # Told once for each amount, also when it was read before the card existed.
    def note_partial(stage, item, partial)
      return stage.delete('noted') if item[:paid]
      return unless partial.positive? && partial >= stage['received'].to_f && partial > stage['noted'].to_f

      stage['noted'] = partial
      (@new_partials ||= []) << [item, partial]
    end

    # The same receipt now covers more of the parcel it had paid.
    def grew?(stage, item)
      source = source_of(item)
      stage.dig('source', 'kind') == 'comprovante' && source['kind'] == 'comprovante' &&
        source['message_id'] == stage.dig('source', 'message_id') && source['amount'].to_f > stage.dig('source', 'amount').to_f
    end

    # The history shows what really came in, not the parcel as it was that day.
    def correct_log(entry, item)
      line = Array(entry['log']).reverse.find { |event| event['stage'] == item[:key] && event['kind'] == 'pago' && event['by'] == AGENT }
      line['amount'] = source_of(item)['amount'] if line
    end

    def locked_now?(stage, item)
      lock = PaymentRules.parse_time(stage['lock'])
      evidence = item[:proof].map { |proof| proof[:at] }.max || PaymentRules.parse_time(item.dig(:review, 'at'))
      lock.present? && evidence.present? && evidence.to_i <= lock.to_i
    end

    def log_review(entry, item, review)
      Payments.log(entry, stage: item[:key], kind: 'conferir', by: AGENT, reason: review['reason'], amount: review['amount'],
                          message_id: review['message_id'], quote: review['quote'], payee: review['payee'])
    end

    # "Sinal a conferir": the line of the timeline, once for each message.
    def note_reviews!
      Array(@new_reviews).each do |item, review|
        amount = review['amount'].to_f.positive? ? format(' (R$ %.2f)', review['amount']).tr('.', ',').gsub(/(\d)(?=(\d{3})+,)/, '\\1.') : ''
        @conversation.messages.create!(
          account_id: @conversation.account_id, inbox_id: @conversation.inbox_id, message_type: :activity,
          content: "Hub Rotta · #{Payments::NAMES[item[:key]]} a conferir#{amount}",
          content_attributes: { rotta_hub: { 'kind' => 'payment_review', 'doc' => 'payment', 'state' => 'review', 'stage' => item[:key],
                                             'amount' => review['amount'], 'reason' => review['reason'], 'freight_id' => @payments.freight_id }.compact }
        )
      rescue ActiveRecord::ActiveRecordError => e
        Rails.logger.warn("[rotta_hub] review note conversation=#{@conversation.display_id}: #{e.class}")
      end
    end

    def note_partials!
      notice = PartialNotice.new(@conversation, @payments.freight_id)
      Array(@wrong_partials).each { |stage, amount| notice.take_back!(stage: stage, received: amount) }
      Array(@new_partials).each do |item, partial|
        notice.tell!(stage: item[:key], received: partial, due: item[:due], source: item[:proof].last[:source])
      end
    end

    # "Sinal pago · R$ 1.000,00" was written with the parcel as it was that day.
    # When its receipt covers the parcel of today, the card says what came in.
    def correct_paid_cards!
      paid = @slots.select do |item|
        item[:hub_paid] && item[:proof].any? && source_of(item)['kind'] == 'comprovante' &&
          (source_of(item)['amount'].to_f - item[:due]).abs <= PaymentRules.tolerance(item[:due])
      end
      return if paid.empty?

      PaidCard.new(@conversation, @payments.freight_id).correct!(paid.to_h { |item| [item[:key], source_of(item)['amount'].to_f] })
    end

    def log_promise(entry, item)
      Payments.log(entry, stage: item[:key], kind: 'promessa', by: AGENT, quote: item[:promise]['text'], when: item[:promise]['when'],
                          message_id: item[:promise]['message_id'])
    end

    def source_of(item)
      proof = item[:proof].last
      counted = item[:proof].select { |entry| entry[:amount] }
      amount = counted.sum { |entry| entry[:amount].to_f }.round(2)
      # A parcel paid in two or more times remembers each part.
      parts = counted.map { |entry| { 'message_id' => entry[:id], 'amount' => entry[:amount] } } if counted.size > 1
      { 'kind' => proof[:source], 'message_id' => proof[:id], 'by' => AGENT, 'method' => proof[:method], 'amount' => amount.positive? ? amount : nil,
        'parts' => parts }.compact
    end

    # The moment on the receipt; with only the day (or nothing), the message's.
    def paid_at(item)
      proof = item[:proof].last
      sent = proof[:at].in_time_zone('America/Sao_Paulo')
      return sent.iso8601 if proof[:paid_on].blank? || proof[:paid_on].to_s.first(10) == sent.strftime('%Y-%m-%d') && proof[:paid_on].to_s.exclude?('T')

      paid = PaymentRules.parse_time(proof[:paid_on]) || sent
      (proof[:paid_on].to_s.include?('T') ? paid : paid + 12.hours).iso8601
    end

    def mark_paid!
      marked = @slots.select { |item| item[:mark] }
      @marked = marked.filter_map do |item|
        @client.set_payment(freight_id: @payments.freight_id, stage: item[:key], paid: true, paid_at: paid_at(item), agent: AGENT,
                            source: SOURCE_TEXT[source_of(item)['kind']])
        @payments.update! { |entry| Payments.log(entry, stage: item[:key], kind: 'pago', by: AGENT, source: source_of(item)['kind'], amount: item[:due], message_id: item[:proof].last[:id]) }
        item[:key]
      rescue Client::Error => e
        Rails.logger.warn("[rotta_hub] payment not marked conversation=#{@conversation.display_id} stage=#{item[:key]}: #{e.message}")
        nil
      end
      Sync.new(@conversation.account, client: @client).sync_contact!(@contact.reload) if @marked.any?
    end

    SOURCE_TEXT = { 'comprovante' => 'comprovante lido', 'equipe_texto' => 'recibo enviado pela equipe', 'equipe_disse' => 'equipe confirmou na conversa' }.freeze

    def report(freight, dry_run:)
      {
        'status' => 'lido', 'freight_id' => freight['id'], 'dry_run' => dry_run, 'messages' => messages.size,
        'unread' => @unread, 'files_read' => @new_reads.size, 'marked' => dry_run ? [] : Array(@marked),
        'stages' => @slots.map do |item|
          { 'key' => item[:key], 'due' => item[:due], 'paid' => item[:hub_paid], 'will_mark' => item[:mark], 'money' => item[:money],
            'source' => item[:proof].any? ? source_of(item) : nil, 'review' => item[:review], 'promise' => item[:promise] }.compact
        end
      }
    end
  end
end
