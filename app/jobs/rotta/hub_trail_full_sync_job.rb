# Safety net for the realtime trail and the backfill of clients already
# registered in the hub. Runs every 10 minutes from config/schedule.yml.
class Rotta::HubTrailFullSyncJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    return unless RottaHub::Client.configured?

    account = Account.find(ENV.fetch('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').to_i)
    RottaHub::Sync.new(account).sync_all!
    # Closed clients whose delivery day is only in the contract.
    Rotta::Calendar::DeliveryFiller.new(account).call
  end
end
