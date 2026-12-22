# The previous questions of this agent about this client, as the model reads
# them: with the pieces delivered and what became of each action.
module GlobalAiAssistant
  module Copilot
    class History
      STATES = { 'pending' => 'esperando aprovação', 'done' => 'aprovada e feita', 'rejected' => 'recusada', 'undone' => 'desfeita', 'failed' => 'falhou' }.freeze

      def self.for(thread, before_id:)
        scope = thread.copilot_messages.where(message_type: %w[user assistant])
        scope = scope.where('id < ?', before_id) if before_id
        entries = scope.order(id: :desc).limit(Agent::HISTORY).reverse.reject { |entry| entry.message['consultation_status'] == 'failed' }
        entries.filter_map { |entry| { role: entry.user? ? 'user' : 'assistant', content: text(entry.message) } }.drop_while { |entry| entry[:role] == 'assistant' }
      end

      def self.text(message)
        parts = [message['content'].to_s.first(Agent::HISTORY_TEXT)]
        Array(message['texts']).each { |item| parts << "[Texto entregue: #{item['title']}]\n#{item['body'].to_s.first(Agent::HISTORY_TEXT)}" }
        parts << "[Texto entregue]\n#{message['suggested_reply'].first(Agent::HISTORY_TEXT)}" if message['suggested_reply'].present?
        Array(message['actions']).each { |item| parts << "[Ação #{STATES.fetch(item['state'], item['state'])}: #{item['title']}]" }
        parts.join("\n\n")
      end
    end
  end
end
