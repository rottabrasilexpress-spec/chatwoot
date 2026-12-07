# Has the assistant answer an archived client who went back to it (see
# Rotta::AutomaticLabels::ArchiveResume): takes it off pause in n8n.
class Rotta::ArchiveResumeJob < ApplicationJob
  queue_as :default

  retry_on ActiveRecord::Deadlocked, wait: :polynomially_longer, attempts: 4
  retry_on RottaAiStatus::ResumeClient::Error, wait: :polynomially_longer, attempts: 4 do |job, error|
    message = Message.find_by(id: job.arguments.first)
    next unless message

    RottaAutomaticLabelLog.create_with(
      account: message.account, conversation: message.conversation, message: message,
      automation_key: 'archive_resume_dispatch', status: 'failed', error_message: error.message.first(240)
    ).find_or_create_by!(account: message.account, event_key: "#{message.id}:archive_resume_dispatch")
  end

  def perform(message_id)
    message = Message.find_by(id: message_id)
    Rotta::AutomaticLabels::Processor.new(message).dispatch_archive_resume if message
  end
end
