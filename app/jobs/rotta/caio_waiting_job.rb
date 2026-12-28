# Every 10 minutes: see Rotta::CaioWaiting.
class Rotta::CaioWaitingJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    account = Account.find_by(id: ENV.fetch('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').to_i)
    return unless account && Rotta::AutomaticLabels::Settings.for(account)['caio_attention']

    Rotta::CaioWaiting.new(account).call
  end
end
