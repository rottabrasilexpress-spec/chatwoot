# "Fazer contrato" on a client's document in the chat: refreshes the move
# profile from the conversation, opens a contract draft in the hub with what
# the chat knows (route, dates, items, helpers, current quote) and uploads the
# client's documents straight to the hub's private storage, where the hub's
# AI reader takes them. Nothing is saved in the hub until the agent saves it.
module RottaHub
  class ContractDraft
    class Error < StandardError; end

    CONTENT_TYPES = %w[application/pdf image/jpeg image/png image/webp].freeze
    EXTENSION_TYPES = { 'pdf' => 'application/pdf', 'jpg' => 'image/jpeg', 'jpeg' => 'image/jpeg',
                        'png' => 'image/png', 'webp' => 'image/webp' }.freeze
    GENERIC_TYPES = ['', 'application/octet-stream', 'binary/octet-stream'].freeze
    MAX_FILES = 5
    MAX_BYTES = 20.megabytes
    UPLOAD_TIMEOUT_SECONDS = 60
    UPLOAD_ATTEMPTS = 2
    PROFILE_KEY = 'rotta_move_profile'.freeze
    MONEY = /R\$[\s\u00a0]*:?[\s\u00a0]*\d{1,3}(?:\.\d{3})*(?:,\d{2})?/
    REFRESH_TTL = 15.minutes.to_i

    Document = Struct.new(:attachment, :bytes, :name, :content_type, :size, keyword_init: true) do
      def content
        bytes || attachment.file.download
      end
    end
    # What the first bytes of each accepted file say.
    SIGNATURES = { 'application/pdf' => '%PDF'.b, 'image/jpeg' => "\xFF\xD8\xFF".b, 'image/png' => "\x89PNG".b, 'image/webp' => 'RIFF'.b }.freeze

    # DISTINCT does not work on messages: content_attributes is a json column.
    def self.with_files(messages)
      messages.incoming.where('EXISTS (SELECT 1 FROM attachments WHERE attachments.message_id = messages.id)').reorder(id: :desc)
    end

    def self.documents_for(message)
      message.attachments.filter_map { |attachment| document_for(attachment) }.first(MAX_FILES)
    end

    def self.document_for(attachment)
      return unless attachment.file.attached?

      blob = attachment.file.blob
      name = blob.filename.to_s
      type = content_type_for(blob.content_type, name)
      return unless type && blob.byte_size.positive? && blob.byte_size <= MAX_BYTES

      Document.new(attachment: attachment, name: name, content_type: type, size: blob.byte_size)
    end

    # A file chosen on the agent's computer: { name, content_type, data (base64) }.
    def self.uploaded_document(file)
      bytes = Base64.strict_decode64(file['data'].to_s)
      type = SIGNATURES.key(SIGNATURES.values.find { |start| bytes.start_with?(start) })
      raise Error, 'Este arquivo não é PDF, JPG, PNG nem WebP de até 20 MB.' unless type && bytes.bytesize <= MAX_BYTES

      name = file['name'].to_s.gsub(%r{[\\/\r\n]}, ' ').squish.first(120).presence || 'documento'
      Document.new(bytes: bytes, name: name, content_type: type, size: bytes.bytesize)
    rescue ArgumentError
      raise Error, 'O arquivo não chegou inteiro. Escolha de novo.'
    end

    # WhatsApp sometimes labels a PDF as a generic binary: the extension decides then.
    def self.content_type_for(content_type, name)
      type = content_type.to_s.downcase.split(';').first.to_s.strip
      type = 'image/jpeg' if type == 'image/jpg'
      return type if CONTENT_TYPES.include?(type)
      return unless GENERIC_TYPES.include?(type)

      EXTENSION_TYPES[File.extname(name.to_s).delete('.').downcase]
    end

    def initialize(conversation:, message:, user:, uploaded: nil, client: Client.new, connection: nil)
      @conversation = conversation
      @message = message
      @uploaded = uploaded
      @user = user
      @client = client
      @connection = connection || Faraday.new { |faraday| faraday.options.timeout = UPLOAD_TIMEOUT_SECONDS }
    end

    def call
      documents = self.class.documents_for(@message)
      raise Error, 'Esta mensagem não tem documento em PDF, JPG, PNG ou WebP de até 20 MB.' if documents.empty?

      # The pop-up's deep reading already ran; if it did not (or the chat got a
      # new message since), a quick reading keeps the request short.
      refresh_profile!(thorough: false) unless recently_refreshed?
      draft = @client.create_draft(payload(documents))
      upload!(Array(draft['uploads']), documents)
      "#{Client.base_url}/?draft=#{draft['id']}"
    end

    # The same draft for the chat's own window: no reading of the conversation
    # here (it runs beside this) and the document is optional.
    def create
      documents = Array.wrap(@message).flat_map { |message| self.class.documents_for(message) }.first(MAX_FILES)
      documents = [self.class.uploaded_document(@uploaded)] if @uploaded
      raise Error, 'Esta mensagem não tem documento em PDF, JPG, PNG ou WebP de até 20 MB.' if @message && documents.empty?

      draft = @client.create_draft(payload(documents))
      upload!(Array(draft['uploads']), documents)
      draft['id']
    end

    # What the chat knows now, for a draft that already exists.
    def values
      payload([]).except(:files)
    end

    # What the contract will receive, each with how sure the chat is of it:
    # ok (the client said it, or it is scheduled), check (confirm in the hub)
    # or missing. The pop-up shows this before the hub opens.
    def preview
      result = refresh_profile!
      Redis::Alfred.set(refresh_key, last_message_id, ex: REFRESH_TTL)
      move = profile
      evidence = result.is_a?(Hash) ? result[:evidence].to_h : {}
      # An address the team typed is confirmed by the team, not by the city the client said.
      kept = result.is_a?(Hash) ? Array(result[:kept_fields]) : []
      evidence = evidence.except(*%w[origin destination].select { |side| kept.include?("#{side}_address") })
      @audit = result.is_a?(Hash) ? result[:audit].to_h : {}
      pickup = NewMove.pickup(@conversation)
      fields = [
        address_check('origin', move, evidence),
        address_check('destination', move, evidence),
        date_check('collection_date', pickup&.starts_on, move['move_date']),
        window_check(move['collection_window']),
        date_check('delivery_date', pickup&.delivery_on, nil),
        value_check(move['budget_value'], evidence['budget_value'], typed: kept.include?('budget_value')),
        items_check(move['items']),
        services_check(move)
      ]
      { fields: fields.map { |field| audited(field) }, audited: @audit.present?, partial: result.is_a?(Hash) ? result[:partial] : true }
    end

    private

    # Same reading as "Preencher com IA", so the latest quote, items and full
    # addresses are used. If the AI is slow or down, the saved profile is used.
    def refresh_profile!(thorough: true)
      return unless defined?(ConversationAi::ProfileService)

      ConversationAi::ProfileService.new(conversation: @conversation, user: @user, thorough: thorough, with_addresses: true).call
    rescue StandardError => e
      Rails.logger.warn("[rotta_hub] contract draft used the saved profile: #{e.class}")
      nil
    end

    def refresh_key
      "rotta_hub:contract_refresh:#{@conversation.id}"
    end

    def last_message_id
      @conversation.messages.maximum(:id).to_s
    end

    # The pop-up has just read the conversation and nothing new arrived since.
    def recently_refreshed?
      Redis::Alfred.get(refresh_key) == last_message_id
    rescue StandardError
      false
    end

    def address_check(side, move, evidence)
      value = confirmed_address(move["#{side}_address"]) || confirmed_address(move[side])
      key = "#{side}_address"
      return { key: key, status: 'missing', value: move[side].to_s.squish.presence, note: 'city_only' } unless value

      source = evidence_message(evidence[key] || evidence[side])
      status = source&.incoming? ? 'ok' : 'check'
      { key: key, status: status, value: value, note: source&.incoming? ? 'client' : 'team', at: source&.created_at&.iso8601 }
    end

    def date_check(key, scheduled, chat_text)
      return { key: key, status: 'ok', value: scheduled.iso8601, note: 'scheduled' } if scheduled
      return { key: key, status: 'check', value: chat_text.to_s.squish, note: 'chat_text' } if chat_text.present?

      { key: key, status: 'missing', value: nil, note: 'none' }
    end

    # The latest quote wins, but the agent confirms it when the conversation
    # shows other amounts after it (another option, a discount, extra items).
    AUDIT_KEYS = { 'origin_address' => 'origin_address', 'destination_address' => 'destination_address',
                   'collection_date' => 'move_date', 'collection_window' => 'collection_window',
                   'freight_value' => 'budget_value', 'items' => 'items' }.freeze

    # The second AI reading has the last word: a doubt turns the row yellow with
    # its reason; a confirmation turns a team-noted value green. A date set in
    # the chat's pickup scheduler stays green whatever the chat text says.
    def audited(field)
      verdict = @audit[AUDIT_KEYS[field[:key]]]
      return field unless verdict.is_a?(Hash) && field[:status] != 'missing'
      return field if field[:key] == 'collection_date' && field[:note] == 'scheduled'

      reason = without_cep(verdict['reason'])
      field = field.merge(reason: reason).compact
      # A doubt that was only about the CEP is no doubt.
      return field.merge(status: 'ok', audited: true) if reason.nil? && verdict['reason'].to_s.match?(CEP_WORD)

      case verdict['verdict']
      when 'uncertain' then field.merge(status: 'check', note: 'audit')
      when 'confirmed', 'corrected' then field.merge(status: 'ok', audited: true)
      else field
      end
    end

    # 28/12/2026: the CEP is not required, so its absence is never told.
    CEP_WORD = /\bCEP\b/i

    # What else is missing on the same line stays ("falta o número e o CEP").
    ADDRESS_WORD = /n[úu]mero|bairro|\brua\b|avenida|cidade|complemento|logradouro|incomplet|mudou|diferente/i

    # "..., mas falta CEP": the whole remark goes, not only the word.
    CEP_ALONE = /,?\s*(?:mas|por[ée]m|e)?\s*(?:falta(?:ndo)?|sem|n[ãa]o\s+(?:h[áa]|tem|consta|informou|informa))\s+(?:o\s+)?CEP\b/i

    def without_cep(reason)
      parts = reason.to_s.split(/(?<=[.;!?])\s+/).filter_map do |part|
        next part unless part.match?(CEP_WORD)

        part = part.sub(CEP_ALONE, '')
        part.gsub(/(?:,|\s+(?:e|nem|ou))?\s*(?:(?:o|do|sem|com)\s+)?\bCEP\b/i, '').squish if part.match?(ADDRESS_WORD)
      end
      parts.join(' ').sub(/;\z/, '.').squish.presence
    end

    def window_check(window)
      text = window.to_s.squish
      return { key: 'collection_window', status: 'check', value: nil, note: 'none' } if text.blank?

      { key: 'collection_window', status: 'check', value: text, note: 'chat_text' }
    end

    def items_check(items)
      lines = items.to_s.split(/\n|;\s*/).map(&:strip).reject(&:blank?)
      return { key: 'items', status: 'missing', value: nil, note: 'none' } if lines.empty?

      { key: 'items', status: 'check', value: lines.size.to_s, note: 'count', list: lines.first(60) }
    end

    # 18/12 (Nayane): the contract names every piece of furniture the team takes
    # apart or puts together, never only "montagem/desmontagem".
    ASSEMBLY_PENDING = /a definir|ainda n(?:ã|a)o or(?:ç|c)ad|pendente|a confirmar/i
    # "NÃO", "NÃO (por conta do cliente)" and "Pendente" are not furniture.
    NO_ASSEMBLY = /\A(?:n(?:ã|a)o\b|nenhum|pendente\b)/i

    def services_check(move)
      list = []
      { 'disassembly_items' => 'Desmontar na origem', 'assembly_items' => 'Montar no destino' }.each do |field, label|
        move[field].to_s.split(/\n|;\s*/).map { |line| line.sub(/\A[•\-*\s]+/, '').sub(/\A(?:✅\s*)?sim\s*(?:→|->|:|-)\s*/i, '').strip }
                   .reject { |line| line.blank? || line.match?(NO_ASSEMBLY) }.each do |line|
          list << "#{label}: #{line}"
        end
      end
      origin = move['helpers_origin'].to_i
      destination = move['helpers_destination'].to_i
      list << "Ajudantes: #{origin} na origem, #{destination} no destino" if origin.positive? || destination.positive?
      furniture = list.reject { |line| line.start_with?('Ajudantes') }

      if furniture.empty?
        return { key: 'services', status: 'missing', value: nil, note: 'services_missing', list: list } if quoted_assembly?
        return { key: 'services', status: 'ok', value: list.first, note: list.empty? ? 'services_none' : 'services_listed', list: list.presence }.compact
      end

      pending = furniture.any? { |line| line.match?(ASSEMBLY_PENDING) }
      { key: 'services', status: pending ? 'check' : 'ok', value: "#{furniture.size} #{furniture.size == 1 ? 'móvel' : 'móveis'}",
        note: pending ? 'services_pending' : 'services_listed', list: list }
    end

    # The last quote the team sent says "MONTAGEM/DESMONTAGEM: ✅ Incluso".
    def quoted_assembly?
      quote = NewMove.scope(@conversation.messages, @conversation.contact).outgoing.where('content ILIKE ?', '%MONTAGEM/DESMONTAGEM%').order(created_at: :desc).first
      quote.present? && quote.content.to_s.match?(%r{MONTAGEM/DESMONTAGEM:\**\s*✅})
    rescue StandardError
      false
    end

    def value_check(budget, evidence, typed: false)
      source = evidence_message(evidence)
      value = budget.to_s.squish.presence
      return { key: 'freight_value', status: 'missing', value: nil, note: 'none' } unless value
      return { key: 'freight_value', status: 'check', value: value, note: typed ? 'team' : 'unverified' } unless source

      others = values_after(source).reject { |amount| money_key(amount) == money_key(value) }.first(3)
      status = others.empty? ? 'ok' : 'check'
      { key: 'freight_value', status: status, value: value, note: others.empty? ? 'latest' : 'several', others: others }
    end

    # Other amounts said after the message the value came from, newest first.
    def values_after(source)
      messages = @conversation.messages.where(private: false).where('id > ?', source.id).where.not(content: [nil, '']).order(id: :desc).limit(40)
      amounts = messages.flat_map { |message| message.content.to_s.scan(MONEY) }
      amounts.map { |amount| amount.sub(/R\$[\s\u00a0]*:?[\s\u00a0]*/, 'R$ ') }.uniq { |amount| money_key(amount) }.first(4)
    end

    def money_key(amount)
      amount.to_s.gsub(/[^\d,]/, '').sub(/,00\z/, '')
    end

    def evidence_message(evidence)
      id = evidence.to_h.with_indifferent_access[:message_id]
      id.present? ? @conversation.messages.find_by(id: id) : nil
    end

    def profile
      @conversation.contact.reload.custom_attributes.to_h[PROFILE_KEY].to_h
    end

    def payload(documents)
      move = profile
      pickup = NewMove.pickup(@conversation)
      {
        kind: 'contract',
        phone: @conversation.contact.phone_number.to_s.gsub(/\D/, ''),
        origin_address: confirmed_address(move['origin_address']) || confirmed_address(move['origin']),
        destination_address: confirmed_address(move['destination_address']) || confirmed_address(move['destination']),
        collection_date: pickup&.starts_on&.iso8601,
        delivery_date: pickup&.delivery_on&.iso8601,
        conversation_id: @conversation.display_id,
        inventory_raw: move['items'].to_s,
        freight_value: move['budget_value'].to_s,
        helpers_origin: move['helpers_origin'].to_i,
        helpers_destination: move['helpers_destination'].to_i,
        notes: notes(move),
        chat_move_date: move['move_date'].to_s,
        disassembly_items: move['disassembly_items'].to_s,
        assembly_items: move['assembly_items'].to_s,
        files: documents.map { |document| { name: document.name, content_type: document.content_type, size: document.size } }
      }
    end

    def notes(move)
      [
        ['Janela de coleta', move['collection_window']],
        ['Montagem', move['assembly_items']],
        ['Desmontagem', move['disassembly_items']],
        ['Observações', move['observations']]
      ].filter_map { |label, value| "#{label}: #{value.to_s.squish}" if value.to_s.squish.present? }.join("\n")
    end

    def confirmed_address(value)
      text = value.to_s.squish
      controller = Api::V1::Accounts::RottaHubController
      text if text.match?(controller::CEP) || (text.match?(controller::STREET) && text.match?(/\d/)) || text.match?(controller::PLANNED_AREA)
    end

    def upload!(uploads, documents)
      raise Error, 'O hub não preparou o envio do documento.' if uploads.size != documents.size

      uploads.zip(documents).each do |upload, document|
        upload_file!(upload['signed_url'], document.content, document.content_type)
      end
    end

    # One retry: a dropped connection to the storage should not cost the
    # agent a second click. The retry overwrites the first, partial try.
    def upload_file!(url, bytes, content_type)
      UPLOAD_ATTEMPTS.times do |attempt|
        response = @connection.put(url, bytes, 'Content-Type' => content_type, 'x-upsert' => attempt.zero? ? 'false' : 'true')
        return if response.success?

        Rails.logger.warn("[rotta_hub] contract document upload HTTP #{response.status} (attempt #{attempt + 1})")
      rescue Faraday::Error => e
        Rails.logger.warn("[rotta_hub] contract document upload #{e.class} (attempt #{attempt + 1})")
      end
      raise Error, 'Não foi possível enviar o documento ao hub. Tente de novo.'
    end
  end
end
