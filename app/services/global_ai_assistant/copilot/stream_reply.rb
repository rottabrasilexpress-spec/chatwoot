require 'json'

# Puts together an answer that arrives as server-sent events: the text, the
# tool calls (their arguments come in slices) and the reasoning blocks that
# must be sent back unchanged when the model continues after a tool.
module GlobalAiAssistant
  module Copilot
    class StreamReply
      attr_reader :error

      # on_tool: called with the name of a tool as soon as the model picks it.
      def initialize(on_tool: nil, &on_text)
        @on_tool = on_tool
        @on_text = on_text
        @buffer = +''
        @text = +''
        @calls = {}
        @reasoning = {}
      end

      def <<(chunk)
        @buffer << chunk.dup.force_encoding(Encoding::BINARY)
        while (index = @buffer.index("\n"))
          read_line(@buffer.slice!(0..index).force_encoding(Encoding::UTF_8).scrub.strip)
        end
        self
      end

      def to_h
        read_line(@buffer.dup.force_encoding(Encoding::UTF_8).scrub.strip)
        @buffer = +''
        {
          text: @text.strip,
          tool_calls: @calls.sort.filter_map { |_, call| call if call['name'].present? },
          reasoning_details: @reasoning.sort.map(&:last),
          finish_reason: @finish_reason, model: @model, usage: @usage
        }
      end

      private

      def read_line(line)
        return unless line.start_with?('data:')

        data = line.delete_prefix('data:').strip
        return if data.empty? || data == '[DONE]'

        event = JSON.parse(data)
        return @error = event['error'].to_h['message'].to_s.presence || 'erro sem detalhes' if event['error']

        @model = event['model'] || @model
        @usage = event['usage'] || @usage
        choice = Array(event['choices']).first.to_h
        @finish_reason = choice['finish_reason'] || @finish_reason
        read_delta(choice['delta'].to_h)
      rescue JSON::ParserError
        nil
      end

      def read_delta(delta)
        Array(delta['reasoning_details']).each_with_index { |detail, position| merge_reasoning(detail, position) }
        Array(delta['tool_calls']).each { |piece| merge_call(piece) }
        piece = delta['content'].to_s
        return if piece.empty?

        @text << piece
        @on_text&.call(@text)
      end

      def merge_call(piece)
        call = @calls[piece['index'].to_i] ||= { 'id' => nil, 'name' => +'', 'arguments' => +'' }
        call['id'] = piece['id'] if piece['id'].present?
        call['name'] << piece.dig('function', 'name').to_s
        @on_tool&.call(call['name']) if call['arguments'].empty? && call['name'].present?
        call['arguments'] << piece.dig('function', 'arguments').to_s
      end

      def merge_reasoning(detail, position)
        saved = @reasoning[detail.fetch('index', position).to_i] ||= {}
        detail.each do |key, value|
          if %w[text summary data].include?(key) && saved[key].is_a?(String) && value.is_a?(String)
            saved[key] += value
          elsif !value.nil?
            saved[key] = value
          end
        end
      end
    end
  end
end
