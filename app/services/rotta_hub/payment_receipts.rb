# The receipts of a freight, each beside the parcel it paid: the photo or the
# PDF the client sent in the conversation, already read by PaymentWatch.
# { 'sinal' => [{ 'id', 'message_id', 'kind', 'name', 'url', 'thumb', 'amount', 'paid_on' }] }
module RottaHub
  class PaymentReceipts
    KINDS = %w[comprovante agendamento].freeze
    MAX_EACH = 6

    def initialize(contact, payments)
      @contact = contact
      @entry = payments.entry
      @stages = payments.stages
    end

    def call
      return {} if readings.empty?

      by_stage = share
      files = attachments(by_stage.values.flatten)
      by_stage.transform_values { |ids| ids.filter_map { |id| view(files[id.to_i], readings[id]) }.first(MAX_EACH) }.reject { |_, list| list.empty? }
    end

    # Which receipts belong to each parcel, as ids of attachments.
    def share
      linked = @stages.to_h { |stage| [stage['key'], ids_of(messages_of(stage))] }
      # Marked by hand: the receipt is known, only nobody said of which parcel.
      # Its own amount tells, from the oldest to the newest.
      left = readings.keys - linked.values.flatten
      left = left.select { |id| PaymentRules.payee_check(readings[id]) == 'ok' }.sort_by { |id| readings[id]['paid_on'].to_s }
      @stages.each do |stage|
        next unless stage['paid'] && linked[stage['key']].empty?

        id = left.find { |item| (readings[item]['amount'].to_f - stage['due']).abs <= PaymentRules.tolerance(stage['due']) }
        linked[stage['key']] = [left.delete(id)] if id
      end
      linked
    end

    private

    # The same receipt sent twice shows once.
    def readings
      @readings ||= @entry['read'].to_h.select { |_, reading| KINDS.include?(reading['kind']) }
                                  .to_a.uniq { |id, reading| reading['transaction_id'].presence || id }.to_h
    end

    def messages_of(stage)
      saved = @entry.dig('stages', stage['key']).to_h
      source = saved['source'].to_h
      parts = Array(source['parts']).pluck('message_id')
      partial = stage['paid'] || !saved['received'].to_f.positive? ? [] : logged(stage['key'])
      [source['message_id'], *parts, *partial, saved.dig('review', 'message_id')].compact.map(&:to_i).uniq
    end

    def logged(key)
      Array(@entry['log']).select { |line| line['stage'] == key && line['kind'] == 'parcial' }.pluck('message_id')
    end

    def ids_of(message_ids)
      readings.select { |_, reading| message_ids.include?(reading['message_id'].to_i) }.keys
    end

    # Only files of this client's own conversations.
    def attachments(ids)
      return {} if ids.empty?

      Attachment.joins(message: :conversation).where(id: ids, conversations: { contact_id: @contact.id, account_id: @contact.account_id })
                .includes(file_attachment: :blob).index_by(&:id)
    end

    def view(attachment, reading)
      return unless attachment&.file&.attached?

      blob = attachment.file.blob
      pdf = ContractDraft.content_type_for(blob.content_type, blob.filename.to_s) == 'application/pdf'
      { 'id' => attachment.id, 'message_id' => attachment.message_id, 'kind' => pdf ? 'pdf' : 'image', 'name' => blob.filename.to_s,
        'url' => attachment.file_url, 'thumb' => pdf ? nil : attachment.thumb_url.presence,
        'amount' => reading['amount'], 'paid_on' => reading['paid_on'], 'scheduled' => (true if reading['kind'] == 'agendamento') }.compact
    end
  end
end
