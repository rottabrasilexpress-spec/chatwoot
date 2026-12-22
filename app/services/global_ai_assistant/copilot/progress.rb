# What the assistant is doing right now, only for the screen of who asked:
# the step and the answer as it is written. Nothing here is saved.
module GlobalAiAssistant
  module Copilot
    class Progress
      EVENT = 'copilot.progress'.freeze
      INTERVAL = 0.15

      def initialize(thread:, request_id:)
        @thread = thread
        @request_id = request_id
        @step = nil
        @sent_at = 0
      end

      def step(name)
        return if name == @step

        @step = name
        push(text: nil)
      end

      def text(content)
        now = Process.clock_gettime(Process::CLOCK_MONOTONIC)
        return if now - @sent_at < INTERVAL

        @sent_at = now
        push(text: Wording.clean(content))
      end

      private

      def push(text:)
        ActionCable.server.broadcast(
          @thread.user.pubsub_token,
          { event: EVENT, data: { account_id: @thread.account_id, thread_id: @thread.id, in_reply_to: @request_id, step: @step, text: text } }
        )
      rescue StandardError => e
        Rails.logger.warn("[Copilot::Progress] #{e.class}")
      end
    end
  end
end
