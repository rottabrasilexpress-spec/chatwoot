# One question to the Pergunte para IA: reads the conversation, lets the model
# use the tools it needs and returns the answer with its cards. It never
# changes the system: what it prepares waits for the agent to approve.
module GlobalAiAssistant
  module Copilot
    class Agent
      class Error < StandardError; end

      FAILURE = 'Não consegui responder agora. Tente de novo.'.freeze

      # quick answers most questions; deep is the "Pensar mais" switch.
      ENGINES = {
        'quick' => { models: %w[deepseek/deepseek-v4.1-flash-1214 anthropic/claude-haiku-5.5], reasoning: { effort: 'low' }, max_tokens: 9_000 },
        'deep' => { models: %w[anthropic/claude-sonnet-5.6 deepseek/deepseek-v4.1-flash-1214], reasoning: { effort: 'medium' }, max_tokens: 16_000 }
      }.freeze
      MAX_TURNS = 6
      HISTORY = 14
      HISTORY_TEXT = 3_000

      def initialize(conversation:, user:, question:, deep: false, history: [], progress: nil, client: StreamClient.new, engine: nil)
        @question = question.to_s.strip
        @engine = engine || ENGINES[deep ? 'deep' : 'quick']
        @snapshot = Snapshot.new(conversation: conversation, user: user)
        @memory = Memory.new(account: conversation.account, user: user)
        @history = history
        @progress = progress
        @client = client
        @toolbox = Toolbox.new(snapshot: @snapshot, question: [@question, *history.pluck(:content)].join("\n"))
        @text = ''
      end

      def call
        @progress&.step('Lendo a conversa')
        messages = Prompt.new(snapshot: @snapshot.to_h, memories: @memory.rules, templates: @memory.templates, length: @memory.length)
                         .messages(history: @history, question: @question)
        MAX_TURNS.times do |turn|
          reply = ask(messages, last: turn == MAX_TURNS - 1)
          @text = reply[:text] if reply[:text].present?
          break if reply[:tool_calls].empty?

          results = reply[:tool_calls].map { |call| [call, run(call)] }
          break if results.none? { |_, result| result.continue }

          messages.concat(turn_messages(reply, results))
        end
        answer
      end

      private

      def ask(messages, last:)
        @progress&.step('Pensando') if messages.last[:role] == 'tool'
        body = {
          models: @engine[:models], messages: messages, tools: Tools.all, tool_choice: last ? 'none' : 'auto',
          reasoning: @engine[:reasoning], max_tokens: @engine[:max_tokens]
        }
        on_tool = ->(name) { @progress&.step(@toolbox.step(name)) }
        reply = @client.call(body, on_tool: on_tool) { |text| @progress&.text(text) }
        @model = reply[:model]
        @usage = [@usage.to_h['cost'].to_f + reply[:usage].to_h['cost'].to_f, reply[:usage]].then { |cost, usage| usage.to_h.merge('cost' => cost) }
        reply
      end

      def run(call)
        @progress&.step(@toolbox.step(call['name']))
        @toolbox.call(call['name'], call['arguments'])
      end

      def turn_messages(reply, results)
        calls = reply[:tool_calls].map { |call| { id: call['id'], type: 'function', function: { name: call['name'], arguments: call['arguments'].presence || '{}' } } }
        assistant = { role: 'assistant', content: reply[:text].presence, tool_calls: calls }
        assistant[:reasoning_details] = reply[:reasoning_details] if reply[:reasoning_details].any?
        [assistant, *results.map { |call, result| { role: 'tool', tool_call_id: call['id'], content: result.content } }]
      end

      def answer
        content = Wording.clean(@text).presence || closing
        raise Error, 'A IA não respondeu.' if content.blank?

        { content: content, texts: @toolbox.texts.presence, actions: @toolbox.actions.presence, lessons: @toolbox.lessons.presence,
          model: @model, cost: @usage.to_h['cost'] }.compact
      end

      def closing
        return 'Está pronto para você aprovar.' if @toolbox.actions.any?
        return 'Está pronto. Confira antes de usar.' if @toolbox.texts.any?

        'Anotado. Vou seguir assim daqui para frente.' if @toolbox.lessons.any?
      end
    end
  end
end
