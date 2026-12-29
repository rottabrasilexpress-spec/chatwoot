# The move may have changed hands in this message (Rotta::LinkedQuotes::Handoff).
class Rotta::LinkedHandoffJob < ApplicationJob
  queue_as :default

  STEPS = { 'numero' => :passed, 'encaminhado' => :forwarded, 'engano' => :wrong, 'valor' => :value_out }.freeze

  retry_on Rotta::AutomaticLabels::HumanNeedClassifier::Error, wait: 5.seconds, attempts: 2 do |job, error|
    Rails.logger.warn("[rotta] vinculo: IA indisponivel message=#{job.arguments.last} #{error.message.first(120)}")
  end

  def perform(kind, message_id)
    message = Message.find_by(id: message_id)
    return unless message

    result = Rotta::LinkedQuotes::Handoff.new(message.conversation).public_send(STEPS.fetch(kind), message)
    Rails.logger.info("[rotta] vinculo: #{kind} conversation=#{message.conversation.display_id} #{result}")
  end
end
