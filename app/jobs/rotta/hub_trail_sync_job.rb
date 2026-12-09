# Realtime trail refresh for one phone, fired by the hub database trigger.
# A single ClickSign event touches the envelope, the signer and the event rows
# at once; the short debounce folds those into one hub request.
class Rotta::HubTrailSyncJob < ApplicationJob
  queue_as :default

  DEBOUNCE_SECONDS = 3

  retry_on RottaHub::Client::Error, wait: 15.seconds, attempts: 3

  def self.schedule(account_id, phone_key)
    queued = Redis::Alfred.set("rotta_hub:trail_sync:#{account_id}:#{phone_key}", 1, nx: true, ex: DEBOUNCE_SECONDS)
    set(wait: DEBOUNCE_SECONDS.seconds).perform_later(account_id, phone_key) if queued
  end

  def perform(account_id, phone_key)
    RottaHub::Sync.new(Account.find(account_id)).sync_keys!([phone_key])
  end
end
