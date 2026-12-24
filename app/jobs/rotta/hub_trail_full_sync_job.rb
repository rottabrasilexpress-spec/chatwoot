# Safety net for the realtime trail and the backfill of clients already
# registered in the hub. Runs every 10 minutes from config/schedule.yml.
class Rotta::HubTrailFullSyncJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    account = Account.find(ENV.fetch('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').to_i)
    Rotta::TwinConversations.join_recent(account)
    tidy_supabase
    return unless RottaHub::Client.configured?

    RottaHub::Sync.new(account).sync_all!
    # Closed clients whose delivery day is only in the contract.
    Rotta::Calendar::DeliveryFiller.new(account).call
    # Moves whose day passed and nobody said whether it happened.
    Rotta::Calendar::Review.call(account)
  end

  private

  # Moves concluded two months ago, conversations erased here and the photos of
  # reports solved long ago leave Supabase.
  def tidy_supabase
    [Rotta::Calendar::Sweep, Rotta::Reports::Sweep].each do |sweep|
      sweep.call
    rescue StandardError => e
      Rails.logger.error("[#{sweep.name}] not tidied: #{e.class} #{e.message.first(160)}")
    end
  end
end
