# "Fazer contrato" read ahead: when the client sends a document, the contract
# check (the AI reads the whole conversation and audits it, up to 2 minutes)
# runs in the background, so the pop-up opens with the result ready.
# A stored check is final only while no new message (from the client, the AI or
# an agent) arrived after it started; private notes and activity do not count.
# With newer messages the pop-up shows it at once and reads again behind it.
module RottaHub
  class ContractPrecheck
    # v2: the checks made while the CEP was still asked for are left behind.
    KEY_PREFIX = 'rotta_hub:contract_precheck:v2:'.freeze
    TTL = 24.hours.to_i
    READING_LIMIT = 5.minutes

    def self.key(conversation)
      "#{KEY_PREFIX}#{conversation.id}"
    end

    def self.signature(conversation)
      conversation.messages.where(private: false, message_type: %i[incoming outgoing]).maximum(:id).to_s +
        move_mark(conversation)
    end

    # The check of the move before says nothing about the new one.
    def self.move_mark(conversation)
      move = NewMove.current(conversation.contact)
      move ? ":#{move['freight_id']}:#{move['since']}" : ''
    end

    def self.read(conversation)
      value = Redis::Alfred.get(key(conversation))
      value.present? ? JSON.parse(value) : nil
    rescue StandardError
      nil
    end

    def self.write(conversation, data)
      Redis::Alfred.set(key(conversation), data.to_json, ex: TTL)
    rescue StandardError => e
      Rails.logger.warn("[rotta_hub] contract precheck write #{e.class}")
    end

    # A finished check that still matches the conversation.
    def self.ready(conversation)
      entry = read(conversation)
      return unless entry && entry['status'] == 'done' && entry['signature'] == signature(conversation)

      entry
    end

    # The last finished check of this move, even with newer messages after it.
    def self.latest(conversation)
      entry = read(conversation)
      return unless entry && entry['signature'].to_s.sub(/\A\d+/, '') == move_mark(conversation)

      entry['status'] == 'done' ? entry.slice('result', 'at') : entry['latest']
    rescue StandardError
      nil
    end

    # A check running now for the conversation as it is.
    def self.running?(conversation)
      entry = read(conversation)
      return false unless entry && entry['status'] == 'reading' && entry['signature'] == signature(conversation)

      Time.zone.parse(entry['started_at'].to_s) > READING_LIMIT.ago
    rescue StandardError
      false
    end

    def self.store_result(conversation, signature, result)
      write(conversation, { status: 'done', signature: signature, at: Time.current.iso8601, result: result })
    end

    def initialize(conversation)
      @conversation = conversation
    end

    def call
      signature = self.class.signature(@conversation)
      latest = self.class.latest(@conversation)
      self.class.write(@conversation, { status: 'reading', signature: signature, started_at: Time.current.iso8601, latest: latest })
      message = @conversation.messages.incoming.order(:id).last
      result = ContractDraft.new(conversation: @conversation, message: message, user: nil).preview
      self.class.store_result(@conversation, signature, result)
      result
    rescue StandardError => e
      self.class.write(@conversation, { status: 'failed', signature: signature, at: Time.current.iso8601, latest: latest })
      Rails.logger.warn("[rotta_hub] contract precheck conversation_id=#{@conversation.id} error=#{e.class}")
      nil
    end
  end
end
