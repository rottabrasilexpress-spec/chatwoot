# Every quote the calculator sent to a contact, newest first, for the timeline
# of the move profile. Like QuoteCubage, it asks an n8n webhook that only reads
# the calculator's database. The message of each quote is found here, so the
# agent can open the conversation right on it.
module RottaHub
  class QuoteHistory
    URL = 'https://saas.via-cargo.com/webhook/rotta-chatwoot-quote-history-v1'.freeze
    CACHE_TTL = 45.seconds
    # The calculator writes the time right after WhatsApp accepts the message.
    BEFORE = 20.minutes
    AFTER = 30.minutes
    # An older request was answered in another way: it is not waiting any more.
    PENDING_FOR = 7.days
    AMOUNT = /R\$\s*(\d{1,3}(?:\.\d{3})+|\d+)(?:,(\d{2}))?/
    # The quote somebody pasted in the conversation without the calculator. It
    # always follows the same model: one or two "Valor:" and the list of items.
    TITLE = 'ORÇAMENTO FINAL - ROTTA BRASIL EXPRESS'.freeze
    PRICE_LINE = /Valor:\*?\s*✅?\s*\*?\s*#{AMOUNT.source}/
    ITEM_LINE = /^\s*•\s*\[(\d{1,4})\]\s*(\S.*?)\s*$/
    # A message with the route and the list is the whole quote: the PDF of that
    # quote is made from it, word for word what the client received.
    WHOLE = /ORIGEM.*INVENT[ÁA]RIO/m

    def initialize(contact)
      @contact = contact
    end

    def call
      phone = @contact.phone_number.to_s.gsub(/\D/, '')
      return empty if phone.length < 10

      rows = Rails.cache.fetch("rotta:quote_history:#{phone}", expires_in: CACHE_TTL, skip_nil: true) { fetch(phone) }
      rows && build(rows)
    end

    private

    def empty
      { 'quotes' => [], 'pending' => nil }
    end

    def fetch(phone)
      response = HTTParty.post(URL, headers: RottaFollowUp::AdminClient.headers, body: { phone: phone }.to_json, timeout: 12)
      body = JSON.parse(response.body.to_s)
      return nil unless response.code.to_i == 200 && body.is_a?(Hash) && body['ok'] == true && body['quotes'].is_a?(Array)

      body['quotes'].grep(Hash)
    rescue StandardError => e
      Rails.logger.warn("[rotta] historico de orcamentos indisponivel: #{e.class}")
      nil
    end

    def build(rows)
      sent = rows.select { |row| row['status'] == 'sent' && row['value'].to_f.positive? && time_of(row) }
      messages = messages_of(sent)
      quotes = sent.filter_map do |row|
        message = messages[row['code']]
        # Without the text and without the message nothing proves it was sent.
        next unless row['has_text'] || message

        row.except('status', 'has_text', 'updated_at').merge(
          'at' => time_of(row).iso8601, 'message_id' => message&.first, 'conversation_id' => message&.second, 'text' => message&.third
        )
      end
      quotes = with_pasted(quotes)
      { 'quotes' => quotes, 'pending' => pending(rows, quotes) }
    end

    # Together in order, the newest first. The same amount sent again right after
    # is the same quote, not a new one.
    def with_pasted(quotes)
      ordered = (quotes + pasted(quotes.pluck('message_id'))).sort_by { |quote| Time.zone.parse(quote['at']) }
      kept = ordered.each_with_object([]) do |quote, list|
        again = quote['kind'] == 'pasted' && list.any? && cents(list.last['value']) == cents(quote['value'])
        list << quote unless again
      end
      kept.reverse
    end

    def pasted(known)
      numbers = @contact.conversations.pluck(:id, :display_id).to_h
      messages = Message.where(account_id: @contact.account_id, conversation_id: numbers.keys, message_type: :outgoing, private: false)
                        .where.not(status: :failed).where('content LIKE ?', "%#{TITLE}%")
                        .order(created_at: :desc).limit(30).pluck(:id, :conversation_id, :created_at, :content)
      messages.reject { |(id, *)| known.include?(id) }.filter_map do |(id, conversation_id, sent_at, content)|
        text = plain(content)
        prices = text.scan(PRICE_LINE).map { |whole, decimals| amount(whole, decimals) / 100.0 }
        next if prices.empty?

        { 'code' => "msg-#{id}", 'kind' => 'pasted', 'at' => sent_at.iso8601, 'value' => prices.first, 'transport_only' => prices.last,
          'items' => text.scan(ITEM_LINE).map { |quantity, name| { 'name' => name, 'quantity' => quantity.to_i } },
          'message_id' => id, 'conversation_id' => numbers[conversation_id], 'text' => whole(content) }
      end
    end

    # A change waiting for the approval of the calculator. Its amount is not
    # decided yet, so it is never sent to the screen.
    def pending(rows, quotes)
      waiting = rows.find { |row| row['status'] != 'sent' && time_of(row) }
      return if waiting.nil? || time_of(waiting) < PENDING_FOR.ago
      return if quotes.any? && Time.zone.parse(quotes.first['at']) >= time_of(waiting)

      { 'at' => time_of(waiting).iso8601, 'kind' => waiting['kind'] }
    end

    def time_of(row)
      Time.zone.parse(row['updated_at'].to_s)
    rescue ArgumentError
      nil
    end

    # { code => [message id, conversation number, text] }
    def messages_of(sent)
      return {} if sent.empty?

      numbers = @contact.conversations.pluck(:id, :display_id).to_h
      candidates = candidates_for(sent, numbers.keys)
      sent.each_with_object({}) do |row, found|
        at = time_of(row)
        near = candidates.select { |(_, _, sent_at, _)| sent_at.between?(at - BEFORE, at + AFTER) }
        message = near.select { |(_, _, _, text)| amounts(text).include?(cents(row['value'])) }
                      .min_by { |(_, _, sent_at, _)| (sent_at - at).abs }
        found[row['code']] = [message[0], numbers[message[1]], whole(message[3])] if message
      end
    end

    def candidates_for(sent, conversation_ids)
      scope = Message.where(account_id: @contact.account_id, conversation_id: conversation_ids, message_type: :outgoing, private: false)
      windows = sent.map { |row| scope.where(created_at: (time_of(row) - BEFORE)..(time_of(row) + AFTER)) }
      windows.reduce(:or).limit(600).pluck(:id, :conversation_id, :created_at, :content)
    end

    def amounts(text)
      plain(text).scan(AMOUNT).map { |whole, decimals| amount(whole, decimals) }
    end

    def whole(content)
      content if content.to_s.match?(WHOLE)
    end

    # "R$ 5.151,17" often comes with a space that does not break the line, and
    # \s does not match it.
    def plain(text)
      text.to_s.tr("\u00A0\u202F", ' ')
    end

    def amount(whole, decimals)
      (whole.delete('.').to_i * 100) + decimals.to_i
    end

    def cents(value)
      (value.to_f * 100).round
    end
  end
end
