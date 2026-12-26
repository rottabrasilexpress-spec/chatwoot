# Every 10 minutes: the clients in Caio Atenção the team already answered and
# whose notice is still on. It covers an AI that was down, a job that was lost
# and whoever was in the label before the notice existed.
class Rotta::PersonAnswerSweepJob < ApplicationJob
  queue_as :scheduled_jobs

  # Each one costs a question to the AI: the rest waits for the next round.
  CHECKS = 12

  def perform
    account = Account.find_by(id: ENV.fetch('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').to_i)
    return unless account && Rotta::AutomaticLabels::Settings.for(account)['caio_attention']

    checks = 0
    account.conversations.where('conversations.cached_label_list ~* ?', 'caio.{0,3}aten').find_each do |conversation|
      break if checks >= CHECKS

      checks += 1 if %i[answered asked later].include?(check(conversation))
    end
  end

  private

  def check(conversation)
    Rotta::PersonNeeded.new(conversation).check
  rescue StandardError => e
    Rails.logger.warn("[Rotta::PersonAnswerSweep] conversation=#{conversation.id} error=#{e.class}")
    :failed
  end
end
