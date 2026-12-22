# What the team taught the assistant: rules on how to work, models of text and
# the length each person prefers. Shared by the account, except preferences.
# Facts of a client never enter here.
module GlobalAiAssistant
  module Copilot
    class Memory
      KINDS = %w[regra modelo].freeze
      RULE_LIMIT = 500
      MODEL_LIMIT = 6_000
      MAX_RULES = 60
      MAX_MODELS = 12
      PERSONAL = /
        \b\d{3}\.?\d{3}\.?\d{3}-?\d{2}\b |            # CPF
        \(?\b\d{2}\)?\s?9?\d{4}[-\s]?\d{4}\b |        # phone
        [\w.+-]+@[\w-]+\.[a-z]{2,} |                  # e-mail
        \b\d{5}-\d{3}\b                               # CEP
      /xi

      def self.check(kind:, title:, body:, replaces: nil)
        kind = KINDS.include?(kind.to_s) ? kind.to_s : 'regra'
        title = title.to_s.squish.first(60)
        body = body.to_s.strip
        raise ArgumentError, 'Informe o título e o texto da regra.' if title.empty? || body.empty?
        raise ArgumentError, "Texto longo demais (máximo #{kind == 'modelo' ? MODEL_LIMIT : RULE_LIMIT} letras)." if body.length > (kind == 'modelo' ? MODEL_LIMIT : RULE_LIMIT)
        raise ArgumentError, 'A regra tem dado pessoal (telefone, CPF, e-mail ou CEP). Escreva de forma geral.' if kind == 'regra' && body.match?(PERSONAL)

        { 'kind' => kind, 'title' => title, 'body' => body, 'replaces' => replaces.to_i.positive? ? replaces.to_i : nil }.compact
      end

      def initialize(account:, user:)
        @account = account
        @user = user
      end

      def rules
        records.select { |record| record.kind == 'regra' }.map { |record| { id: record.id, title: record.title, body: record.body } }
      end

      def templates
        saved = records.select { |record| record.kind == 'modelo' }.to_h { |record| [record.title, record.body] }
        taken = saved.keys.map { |title| Wording.key(title) }
        Templates::DEFAULTS.reject { |title, _| taken.include?(Wording.key(title)) }.merge(saved)
      end

      def length
        preference('tamanho') || 'normal'
      end

      def all
        scope.order(:kind, :created_at).to_a
      end

      # Saves a checked lesson. A rule that corrects another takes its place.
      def save!(lesson, origin:, message_id: nil)
        previous = scope.where(kind: lesson['kind'])
        record = previous.find_by(id: lesson['replaces']) if lesson['replaces']
        record ||= previous.to_a.find { |item| Wording.key(item.title) == Wording.key(lesson['title']) }
        raise ArgumentError, 'A lista de regras está cheia. Apague alguma em "O que eu aprendi".' if record.nil? && full?(lesson['kind'])

        record ||= RottaAiMemory.new(account: @account, kind: lesson['kind'])
        source = { 'origin' => origin, 'message_id' => message_id, 'before' => (record.body if record.persisted?) }.compact
        record.update!(user: @user, title: lesson['title'], body: lesson['body'], active: true, source: source)
        record
      end

      def set_preference(title, body)
        record = RottaAiMemory.find_or_initialize_by(account: @account, user: @user, kind: 'preferencia', title: title)
        record.update!(body: body, active: true)
      end

      private

      def scope
        RottaAiMemory.where(account: @account, active: true).where.not(kind: 'preferencia')
      end

      def records
        @records ||= all
      end

      def full?(kind)
        scope.where(kind: kind).count >= (kind == 'modelo' ? MAX_MODELS : MAX_RULES)
      end

      def preference(title)
        RottaAiMemory.where(account: @account, user: @user, kind: 'preferencia', title: title, active: true).pick(:body)
      end
    end
  end
end
