# The words of one conversation, for the assistant and for the summary of the
# two: what was said, by whom, without streets, documents or long numbers.
class Rotta::LinkedQuotes::Talk
  LL = Rotta::LinkedQuotes
  PRIVATE_LINE = /\b(?:rua|r\.|av\.?|avenida|alameda|travessa|rodovia|estrada|quadra|lote|cep|cpf|cnpj|rg|cnh|pix|senha)\b/i
  FILE_ONLY = /\A\[\w+\]\z/
  LONG_NUMBER = /\d[\d.\s-]{6,}\d/

  def initialize(contact)
    @contact = contact
    @conversation = LL::Moves.new(contact, remote: false).conversation
  end

  # The last lines, oldest first: "- Ana: ...".
  def lines(since: 60.days.ago, limit: 14, size: 170)
    return [] if @conversation.nil?

    list = @conversation.messages.where(private: false, message_type: [:incoming, :outgoing]).where('messages.created_at > ?', since)
                        .includes(:attachments).reorder(id: :desc).limit(limit * 3).to_a.reverse
    list.filter_map { |item| line(item, size) }.last(limit)
  end

  def last_quote
    @conversation&.messages&.where(message_type: :outgoing, private: false)&.where('content LIKE ?', "%#{RottaHub::QuoteHistory::TITLE}%")
                 &.reorder(id: :desc)&.first
  end

  private

  def line(item, size)
    text = Rotta::AutomaticLabels::CaioRules.clean(item.content).squish
    text = spoken(item) if text.blank? || text.match?(FILE_ONLY)
    return if text.to_s.length < 3 || text.match?(/ORÇAMENTO/) || text.match?(PRIVATE_LINE)

    "- #{item.incoming? ? LL.first_name(@contact) : 'Rotta'}: #{text.gsub(LONG_NUMBER, '•••').truncate(size)}"
  end

  # What was said in an audio, once the chat has it written.
  def spoken(item)
    item.attachments.filter_map { |file| file.meta.to_h['transcribed_text'].presence }.join(' ').squish.presence
  end
end
