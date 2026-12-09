# Called by the hub database trigger (pg_net) whenever a customer, freight,
# envelope or signer changes. The body only names the affected phones; the
# trail itself is fetched back from the hub API by Rotta::HubTrailSyncJob.
class Webhooks::RottaHubController < ActionController::API
  ACCOUNT_ID = ENV.fetch('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').to_i
  MAX_PHONES = 20

  def create
    return head :unauthorized unless authorized?

    phones = params[:phones].is_a?(Array) ? params[:phones] : []
    keys = phones.filter_map { |phone| RottaHub::PhoneKey.for_hub(phone) }.uniq.first(MAX_PHONES)
    keys.each { |key| Rotta::HubTrailSyncJob.schedule(ACCOUNT_ID, key) }
    head :accepted
  end

  private

  def authorized?
    secret = ENV.fetch('ROTTA_HUB_SECRET', '').to_s
    provided = request.headers['X-Rotta-Hub-Secret'].to_s
    secret.bytesize >= 32 && ActiveSupport::SecurityUtils.secure_compare(provided, secret)
  end
end
