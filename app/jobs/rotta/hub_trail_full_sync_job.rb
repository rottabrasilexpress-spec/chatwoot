# Safety net for the realtime trail and the backfill of clients already
# registered in the hub. Runs every 10 minutes from config/schedule.yml.
class Rotta::HubTrailFullSyncJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    tidy_calendar_record
    return unless RottaHub::Client.configured?

    account = Account.find(ENV.fetch('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').to_i)
    RottaHub::Sync.new(account).sync_all!
    # Closed clients whose delivery day is only in the contract.
    Rotta::Calendar::DeliveryFiller.new(account).call
    # Moves whose day passed and nobody said whether it happened.
    Rotta::Calendar::Review.call(account)
  end

  private

  # Moves concluded two months ago, and conversations erased here, leave the
  # calendar's record in Supabase.
  def tidy_calendar_record
    Rotta::Calendar::Sweep.call
  rescue StandardError => e
    Rails.logger.error("[Rotta::Calendar] record not tidied: #{e.class} #{e.message.first(160)}")
  end
end
