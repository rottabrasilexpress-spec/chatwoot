# The contract signed outside ClickSign: GOV.BR, paper. ClickSign never hears
# about it, so somebody of the team confirms it here and the hub keeps who did.
# From then on the contract is "signed" everywhere (charges, labels, AI).
module RottaHub
  class OutsideSignature
    class Error < StandardError; end

    WAYS = { 'gov' => 'GOV.BR', 'paper' => 'papel', 'other' => 'outro jeito' }.freeze
    # A contract that never left, was canceled or is already signed has no mark.
    OPEN = %w[sent viewed expired refused].freeze
    MAX_PAPERS = 5
    MAX_BYTES = 20.megabytes
    # The signed copy comes after the contract went out; the clock of ClickSign
    # may be some minutes ahead.
    BEFORE_SENT = 1.hour

    def initialize(contact, envelope_id, user: nil)
      @contact = contact
      @envelope_id = envelope_id.to_s
      @user = user
    end

    # The PDFs the client sent since the contract went out, newest first, with
    # what each one carries. A mark found is a hint for the person, not a proof.
    def papers
      ensure_contract!
      files = pdfs.first(MAX_PAPERS)
      files.map do |message, attachment|
        { message_id: message.id, name: attachment.file.filename.to_s, sent_at: message.created_at.iso8601, signature: self.class.signature_of(bytes_of(attachment)) }
      end
    end

    def mark!(way:, message_id: nil)
      contract = ensure_contract!
      raise Error, 'Escolha como o cliente assinou.' unless WAYS.key?(way.to_s)
      raise Error, 'O contrato não está esperando assinatura. Atualize a página e confira.' unless OPEN.include?(contract['state'])

      message = message_id.present? ? pdfs.map(&:first).find { |item| item.id == message_id.to_i } : nil
      raise Error, 'Não achei este PDF na conversa. Atualize a página e escolha de novo.' if message_id.present? && message.nil?

      Client.new.outside_signature(envelope_id: @envelope_id, op: 'mark', way: way.to_s, agent: @user&.name, message_id: message&.id,
                                   signed_at: (message&.created_at || Time.current).iso8601)
    end

    def undo!
      raise Error, 'Este contrato não está marcado como assinado por fora.' if ensure_contract!['outside'].blank?

      Client.new.outside_signature(envelope_id: @envelope_id, op: 'undo', agent: @user&.name)
    end

    # [bytes, name] of the PDF the client sent back.
    def paper
      id = contract.to_h.dig('outside', 'message_id')
      attachment = id && attachments(Message.where(id: id)).first&.last
      raise Error, 'O contrato foi assinado por fora e nenhum PDF foi escolhido quando marcaram. Procure na conversa.' unless attachment

      [attachment.file.download, "assinado-#{attachment.file.filename}"]
    rescue ActiveStorage::FileNotFoundError
      raise Error, 'O PDF que o cliente mandou não está mais guardado.'
    end

    # 'gov' or 'digital' when the PDF carries a digital signature, or nil.
    def self.signature_of(bytes)
      data = bytes.to_s.b
      return unless data.include?('/ByteRange') && data.match?(%r{/(adbe\.pkcs7|adbe\.x509|ETSI\.(CAdES|RFC3161))}n)

      # The certificate inside the signature is written in hexadecimal.
      inside = data.scan(%r{/Contents\s*<([0-9A-Fa-f\s]{64,})>}n).map { |(hex)| [hex.delete('^0-9A-Fa-f')].pack('H*') }.join
      (data + inside).match?(/gov[.\-]?br|Governo Federal do Brasil/in) ? 'gov' : 'digital'
    end

    private

    def contract
      @contract ||= Array(TrailStore.value_for(@contact)&.dig('freights')).map { |freight| freight.dig('docs', 'contract').to_h }
                                                                         .find { |doc| doc['envelope_id'] == @envelope_id }
    end

    def ensure_contract!
      contract || raise(Error, 'Contrato não encontrado na trilha deste cliente.')
    end

    def pdfs
      @pdfs ||= begin
        sent = Time.zone.parse(contract['sent_at'].to_s)
        scope = Message.incoming.where(conversation_id: @contact.conversations.select(:id))
        scope = scope.where(created_at: (sent - BEFORE_SENT)..) if sent
        attachments(scope.order(created_at: :desc).limit(200))
      end
    end

    def attachments(messages)
      # No DISTINCT here: messages has json columns, which PostgreSQL cannot compare.
      messages.where('EXISTS (SELECT 1 FROM attachments WHERE attachments.message_id = messages.id)').includes(attachments: { file_attachment: :blob }).flat_map do |message|
        message.attachments.select { |attachment| pdf?(attachment) }.map { |attachment| [message, attachment] }
      end
    end

    def pdf?(attachment)
      return false unless attachment.file.attached?

      attachment.file.content_type.to_s.include?('pdf') || attachment.file.filename.to_s.downcase.end_with?('.pdf')
    end

    def bytes_of(attachment)
      attachment.file.byte_size.to_i <= MAX_BYTES ? attachment.file.download : ''
    rescue ActiveStorage::FileNotFoundError
      ''
    end
  end
end
