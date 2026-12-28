# The client's identity document (CNH, RG, CPF, CNPJ) found among what he sent,
# and everything a contract needs from it done ahead: the file goes to the hub
# in a contract draft and is read there, so "Fazer contrato" opens filled in.
#
# additional_attributes['rotta_client_paper'] tells the screen which message it
# is (never what is written on it); what was read stays in Redis with the draft.
module RottaHub
  class ClientPaper
    KEY = 'rotta_client_paper'.freeze
    LABELS = (Rotta::AutoProfileJob::ACTIVE_LABELS + %w[caio-atencao]).freeze
    # The hub keeps a draft for three days.
    READY_TTL = 60.hours.to_i
    KIND_TTL = 30.days.to_i
    RECENT_MESSAGES = 30
    LOOKED_AT = 9
    AT_A_TIME = 3
    # Front and back of the same document come one after the other.
    SAME_PAPER = 15.minutes
    TWO_SIDED = %w[rg cpf].freeze

    # Clients with a quote in hand whose contract was not made yet.
    def self.follows?(conversation)
      return false unless conversation&.contact && conversation.account_id == Rotta::AutoProfileJob.account_id && !conversation.rotta_archived?

      labels = conversation.label_list.map { |label| Rotta::AutoProfileJob.canonical(label) }
      labels.intersect?(LABELS) && !contract_made?(conversation.contact)
    end

    def self.contract_made?(contact)
      return false if NewMove.current(contact)

      Array(TrailStore.value_for(contact)&.dig('freights')).any? do |freight|
        freight['status'] == 'active' && ClosedLabel::MADE_STATES.include?(freight.dig('docs', 'contract', 'state'))
      end
    end

    def initialize(conversation, user: nil, reader: nil)
      @conversation = conversation
      @user = user
      @reader = reader
    end

    # What is ready now, without reading anything.
    def ready
      data = JSON.parse(Redis::Alfred.get(redis_key('ready')).presence || 'null')
      data if data.is_a?(Hash) && data['draft_id'].present?
    rescue JSON::ParserError
      nil
    end

    # Whether some file of the conversation was never looked at.
    def search?
      mark.present? || candidates.any? { |message| Redis::Alfred.get(kind_key(message)).blank? }
    end

    # A file has just arrived.
    def arrived!(message)
      kind = kind_of(message)
      identity?(kind) ? prepare!(message, kind) : nil
    end

    # "Fazer contrato" with nothing ready: the newest identity document.
    def find!
      found = ready
      return found if found

      candidates.first(LOOKED_AT).each_slice(AT_A_TIME) do |group|
        look_at(group)
        message = group.find { |item| identity?(Redis::Alfred.get(kind_key(item))) }
        return prepare!(message, Redis::Alfred.get(kind_key(message))) if message
      end
      nil
    end

    # The contract was made with it, or it is not needed.
    def settle!
      Redis::Alfred.delete(redis_key('ready'))
      change!(nil)
    end

    private

    def prepare!(message, kind)
      messages = with_other_side(message, kind)
      change!('message_ids' => messages.map(&:id), 'kind' => kind, 'at' => message.created_at.iso8601)
      draft_id = ContractDraft.new(conversation: @conversation, message: messages, user: @user).create
      DocumentDesk.grant!(@conversation.contact, 'draft', draft_id)
      reading = read(draft_id)
      data = { 'message_ids' => messages.map(&:id), 'kind' => kind, 'draft_id' => draft_id, 'reading' => reading }
      Redis::Alfred.set(redis_key('ready'), data.to_json, ex: READY_TTL) if reading
      data
    end

    def read(draft_id)
      Client.new(timeout: DocumentDesk::TIMEOUTS['read']).document({ action: 'read', draft_id: draft_id })
    rescue Client::Error => e
      Rails.logger.warn("[rotta_hub] client paper read #{e.class}")
      nil
    end

    def with_other_side(message, kind)
      return [message] unless TWO_SIDED.include?(kind)

      other = candidates.find do |item|
        item.id < message.id && message.created_at - item.created_at <= SAME_PAPER && TWO_SIDED.include?(Redis::Alfred.get(kind_key(item)))
      end
      [other, message].compact
    end

    # Newest first; a PDF is more often a document than a photo is.
    def candidates
      @candidates ||= begin
        scope = NewMove.scope(@conversation.messages, @conversation.contact).incoming.joins(:attachments).distinct
        list = scope.reorder(id: :desc).limit(RECENT_MESSAGES).select { |message| ContractDraft.documents_for(message).any? }
        list.partition { |message| ContractDraft.documents_for(message).any? { |file| file.content_type == 'application/pdf' } }.flatten
      end
    end

    def identity?(kind)
      PaperReader::KINDS.include?(kind)
    end

    def kind_of(message)
      look_at([message])
      Redis::Alfred.get(kind_key(message)).presence
    end

    # The files are fetched here; only the reading goes side by side.
    def look_at(messages)
      waiting = messages.reject { |message| Redis::Alfred.get(kind_key(message)).present? }
      files = waiting.filter_map do |message|
        file = ContractDraft.documents_for(message).first
        [message, file.content, file.content_type, file.name] if file
      end
      files.map { |message, bytes, type, name| [message, Thread.new { seen(bytes, type, name) }] }.each do |message, thread|
        kind = thread.value
        Redis::Alfred.set(kind_key(message), kind, ex: KIND_TTL) if kind
      end
    end

    def seen(bytes, type, name)
      (@reader || PaperReader.new).kind(bytes: bytes, content_type: type, name: name)
    rescue StandardError => e
      Rails.logger.warn("[rotta_hub] client paper kind #{e.class}")
      nil
    end

    def mark
      (@conversation.additional_attributes || {})[KEY].presence
    end

    def change!(value)
      changed = @conversation.with_lock do
        next false if mark == value

        attributes = (@conversation.additional_attributes || {}).deep_dup
        value ? attributes[KEY] = value : attributes.delete(KEY)
        @conversation.update!(additional_attributes: attributes)
        true
      end
      Rotta::PersonNeeded.refresh_screens(@conversation) if changed
      changed
    end

    def kind_key(message)
      "rotta_hub:client_paper:kind:#{message.id}"
    end

    def redis_key(name)
      "rotta_hub:client_paper:#{name}:#{@conversation.id}"
    end
  end
end
