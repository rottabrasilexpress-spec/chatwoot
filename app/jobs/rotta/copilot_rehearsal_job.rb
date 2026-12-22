# Answers a question about a conversation without saving, sending or
# preparing anything: how the Pergunte para IA is checked before going live.
class Rotta::CopilotRehearsalJob < ApplicationJob
  queue_as :default

  TTL = 15.minutes.to_i

  def perform(key, conversation_id, user_id, question, engine, history)
    started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    answer = GlobalAiAssistant::Copilot::Agent.new(
      conversation: Conversation.find(conversation_id), user: User.find(user_id), question: question,
      engine: engine.symbolize_keys, history: history.map(&:symbolize_keys)
    ).call
    save(key, answer.merge(seconds: (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started).round(1)))
  rescue StandardError => e
    save(key, error: "#{e.class}: #{e.message}".first(400))
  end

  private

  def save(key, data)
    Redis::Alfred.set(key, data.to_json, ex: TTL)
  end
end
