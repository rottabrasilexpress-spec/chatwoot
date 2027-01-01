# Once an hour, only when somebody wrote something new. See Rotta::Team::Auditor.
class Rotta::TeamAuditJob < ApplicationJob
  queue_as :scheduled_jobs

  def perform
    Account.active.find_each { |account| Rotta::Team::Auditor.new(account).call if account.account_users.exists?(user_id: Rotta::Team::MASTER_ID) }
  end
end
