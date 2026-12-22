require 'json'
require 'net/http'

# OpenRouter for the Pergunte para IA: function calling, with the answer
# arriving in pieces so the agent sees it being written.
module GlobalAiAssistant
  module Copilot
    class StreamClient
      class Error < StandardError; end

      ENDPOINT = URI('https://openrouter.ai/api/v1/chat/completions')
      OPEN_TIMEOUT = 8
      # The longest silence accepted between two pieces (deep reasoning is quiet).
      READ_TIMEOUT = 100

      def self.available?
        ENV['OPENROUTER_API_KEY'].to_s.strip.present?
      end

      def initialize(api_key: ENV.fetch('OPENROUTER_API_KEY', nil))
        @api_key = api_key.to_s.strip
      end

      # Yields the text written so far. Returns StreamReply#to_h.
      def call(body, on_tool: nil, &)
        raise Error, 'OPENROUTER_API_KEY ausente' if @api_key.blank?

        reply = StreamReply.new(on_tool: on_tool, &)
        request = Net::HTTP::Post.new(ENDPOINT, headers)
        request.body = body.merge(stream: true, usage: { include: true }).to_json
        Net::HTTP.start(ENDPOINT.host, ENDPOINT.port, use_ssl: true, open_timeout: OPEN_TIMEOUT, read_timeout: READ_TIMEOUT) do |http|
          http.request(request) do |response|
            raise Error, "OpenRouter HTTP #{response.code}: #{response.read_body.to_s.squish.first(240)}" unless response.is_a?(Net::HTTPSuccess)

            response.read_body { |chunk| reply << chunk }
          end
        end
        raise Error, "OpenRouter: #{reply.error}" if reply.error

        reply.to_h
      rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, EOFError, IOError, OpenSSL::SSL::SSLError, SystemCallError => e
        raise Error, "Falha de rede (#{e.class})"
      end

      private

      def headers
        {
          'Content-Type' => 'application/json',
          'Accept' => 'text/event-stream',
          'Authorization' => "Bearer #{@api_key}",
          'HTTP-Referer' => ENV.fetch('FRONTEND_URL', 'https://atendimento.via-cargo.com'),
          'X-Title' => 'Chatwoot Rotta Pergunte para IA'
        }
      end
    end
  end
end
