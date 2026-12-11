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

    Document = Struct.new(:attachment, :name, :content_type, :size, keyword_init: true)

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

    # WhatsApp sometimes labels a PDF as a generic binary: the extension decides then.
    def self.content_type_for(content_type, name)
      type = content_type.to_s.downcase.split(';').first.to_s.strip
      type = 'image/jpeg' if type == 'image/jpg'
      return type if CONTENT_TYPES.include?(type)
      return unless GENERIC_TYPES.include?(type)

      EXTENSION_TYPES[File.extname(name.to_s).delete('.').downcase]
    end

    def initialize(conversation:, message:, user:, client: Client.new, connection: nil)
      @conversation = conversation
      @message = message
      @user = user
      @client = client
      @connection = connection || Faraday.new { |faraday| faraday.options.timeout = UPLOAD_TIMEOUT_SECONDS }
    end

    def call
      documents = self.class.documents_for(@message)
      raise Error, 'Esta mensagem não tem documento em PDF, JPG, PNG ou WebP de até 20 MB.' if documents.empty?

      refresh_profile!
      draft = @client.create_draft(payload(documents))
      upload!(Array(draft['uploads']), documents)
      "#{Client.base_url}/?draft=#{draft['id']}"
    end

    private

    # Same reading as "Preencher com IA", so the latest quote and items are
    # used. If the AI is slow or down, the profile already saved is used.
    def refresh_profile!
      return unless defined?(ConversationAi::ProfileService)

      ConversationAi::ProfileService.new(conversation: @conversation, user: @user).call
    rescue StandardError => e
      Rails.logger.warn("[rotta_hub] contract draft used the saved profile: #{e.class}")
    end

    def profile
      @conversation.contact.reload.custom_attributes.to_h[PROFILE_KEY].to_h
    end

    def payload(documents)
      move = profile
      pickup = @conversation.rotta_pickup
      {
        kind: 'contract',
        phone: @conversation.contact.phone_number.to_s.gsub(/\D/, ''),
        origin_address: confirmed_address(move['origin']),
        destination_address: confirmed_address(move['destination']),
        collection_date: pickup&.starts_on&.iso8601,
        delivery_date: pickup&.delivery_on&.iso8601,
        conversation_id: @conversation.display_id,
        inventory_raw: move['items'].to_s,
        freight_value: move['budget_value'].to_s,
        helpers_origin: move['helpers_origin'].to_i,
        helpers_destination: move['helpers_destination'].to_i,
        notes: notes(move),
        chat_move_date: move['move_date'].to_s,
        files: documents.map { |document| { name: document.name, content_type: document.content_type, size: document.size } }
      }
    end

    def notes(move)
      [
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
        upload_file!(upload['signed_url'], document.attachment.file.download, document.content_type)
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
