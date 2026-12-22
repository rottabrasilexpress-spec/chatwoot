# Answers a question the agent made to the Pergunte para IA. The answer is
# private to who asked and carries what the AI prepared: texts, actions waiting
# for approval and what it learned.
class ConversationAi::ResponseJob < ApplicationJob
  queue_as :default
  self.enqueue_after_transaction_commit = :always

  def perform(copilot_thread_id:, user_id:, message:, conversation_id: nil, request_message_id: nil)
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
    thread = CopilotThread.includes(:account, :private_conversation).find(copilot_thread_id)
    conversation = thread.private_conversation
    raise ActiveRecord::RecordNotFound, 'Conversation not found for Copilot thread' if conversation.blank?

    user = thread.account.users.find(user_id)
    return unless user.id == thread.user_id && can_see?(user, conversation, thread.account)

    request = thread.copilot_messages.find_by(id: request_message_id, message_type: :user) if request_message_id
    replies = thread.copilot_messages.where(message_type: :assistant).where("message->>'in_reply_to' = ?", request_message_id.to_s)
    return if request_message_id && (request.blank? || replies.exists?)

    answer = GlobalAiAssistant::Copilot::Agent.new(
      conversation: conversation, user: user, question: message,
      deep: request&.message&.fetch('conversation_ai_mode', nil) == 'deep',
      history: GlobalAiAssistant::Copilot::History.for(thread, before_id: request_message_id),
      progress: GlobalAiAssistant::Copilot::Progress.new(thread: thread, request_id: request_message_id)
    ).call
    save_response(thread, replies, request_message_id, answer.slice(:content, :texts, :actions, :model), answer[:lessons])
    log(thread, answer, started_at)
  rescue StandardError => e
    raise if thread.nil?

    Rails.logger.error("[ConversationAi] error=#{e.class} thread_id=#{thread.id} #{e.message.to_s.first(200)}")
    return if replies.nil?

    save_response(thread, replies, request_message_id, { content: GlobalAiAssistant::Copilot::Agent::FAILURE, consultation_status: 'failed' })
  end

  private

  def can_see?(user, conversation, account)
    ConversationPolicy.new({ user: user, account: account, account_user: account.account_users.find_by!(user: user) }, conversation).show?
  end

  def save_response(thread, replies, request_message_id, answer, lessons = nil)
    thread.with_lock do
      return if request_message_id && replies.exists?

      learned = learn(thread, lessons, request_message_id)
      thread.copilot_messages.create!(
        message_type: :assistant,
        message: answer.merge(assistant: 'Pergunte para IA', in_reply_to: request_message_id, learned: learned.presence).compact
      )
    end
  end

  def learn(thread, lessons, request_message_id)
    memory = GlobalAiAssistant::Copilot::Memory.new(account: thread.account, user: thread.user)
    Array(lessons).filter_map do |lesson|
      record = memory.save!(lesson, origin: 'conversa', message_id: request_message_id)
      { id: record.id, kind: record.kind, title: record.title, body: record.body }
    rescue ArgumentError => e
      Rails.logger.info("[ConversationAi] regra não guardada: #{e.message}")
      nil
    end
  end

  def log(thread, answer, started_at)
    seconds = (Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at).round(1)
    Rails.logger.info("[ConversationAi::Timing] thread_id=#{thread.id} model=#{answer[:model]} seconds=#{seconds} cost=#{answer[:cost]}")
  end
end
