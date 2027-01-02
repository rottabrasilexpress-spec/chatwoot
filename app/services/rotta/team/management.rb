# What a lead does with somebody who answers customers: permissions, pause,
# working hours, disconnect and dismiss. The queue belongs to everybody here, so
# there are no customers to hand over. It never
# reaches a lead: the manager is an administrator, and only the master is above.
class Rotta::Team::Management
  Error = Rotta::Team::Invites::Error
  CLOCK = /\A([01]\d|2[0-3]):[0-5]\d\z/

  def initialize(account, lead)
    @account = account
    @lead = lead
  end

  def permissions!(user_id, changes)
    member = member!(user_id)
    wanted = changes.to_h.slice(*Rotta::Team::Access::PERMISSIONS.keys).transform_values { |value| value == true }
    member.with_lock { member.update!(permissions: member.permissions.merge(wanted)) }
    member
  end

  def pause!(user_id, paused)
    member = member!(user_id)
    member.update!(paused_at: paused ? Time.current : nil)
    disconnect(member.user) if paused
    member
  end

  def hours!(user_id, hours)
    member = member!(user_id)
    member.update!(hours: hours.presence && checked_hours(hours))
    disconnect(member.user) if member.blocked
    member
  end

  # Only the master chooses, for anybody else of the company, leads included.
  def skip_news!(user_id, allowed)
    fail!('Só o master escolhe quem pode pular as novidades.', :forbidden) unless @lead.id == Rotta::Team::MASTER_ID
    target = @account.account_users.where.not(user_id: Rotta::Team::MASTER_ID).find_by(user_id: user_id) || fail!('Esta pessoa não está mais na equipe.', :not_found)
    if allowed
      RottaNewsSkip.create_or_find_by!(account: @account, user_id: target.user_id)
    else
      RottaNewsSkip.where(account: @account, user_id: target.user_id).find_each(&:destroy!)
    end
    # The chat this person has open changes without a reload.
    ActionCable.server.broadcast(target.user.pubsub_token, { event: 'rotta_team.news', data: { account_id: @account.id, skip_news: allowed } })
  end

  # "Integração" from the beginning, on the screen of the person right away.
  def train_again!(user_id)
    Rotta::Team::Training.again!(@account, member!(user_id).user)
  end

  # Every device out; the person can come in again with the password.
  def disconnect!(user_id)
    member = member!(user_id)
    disconnect(member.user)
    member
  end

  # The account closes and the history stays.
  def dismiss!(user_id, reason: nil)
    member = member!(user_id)
    token = member.user.pubsub_token
    RottaTeamMember.transaction do
      member.lock!
      member.update!(status: 'left', left_by_id: @lead.id, left_at: Time.current,
                     left_details: { 'reason' => reason.to_s.squish.first(300).presence, 'name' => member.user.name, 'email' => member.user.email }.compact)
      RottaTeamInvite.where(account: @account).open.select { |invite| Rotta::Team::Invites.same?(invite.phone, member.phone) }
                     .each { |invite| invite.update!(status: 'canceled', password_digest: nil, code_mark: nil) }
      close_account(member.user)
    end
    say_out(token)
    member
  end

  private

  def fail!(message, status = :unprocessable_entity)
    raise Error.new('team', message, status)
  end

  def member!(user_id)
    RottaTeamMember.active.where(account: @account).find_by(user_id: user_id) || fail!('Esta pessoa não está mais na equipe de atendimento.', :not_found)
  end

  def checked_hours(hours)
    hours = hours.to_h.stringify_keys
    days = Array(hours['days']).map(&:to_i).uniq.sort
    from, to = hours.values_at('from', 'to').map(&:to_s)
    valid = days.any? && days.all? { |day| day.between?(0, 6) } && [from, to].all? { |time| time.match?(CLOCK) } && to > from
    fail!('Escolha ao menos um dia e um horário de fim depois do começo.') unless valid
    { 'days' => days, 'from' => from, 'to' => to }
  end

  # rubocop:disable Rails/SkipsModelValidations
  def disconnect(user)
    token = user.pubsub_token
    UserSession.where(user_id: user.id).delete_all
    user.update_columns(tokens: {}, pubsub_token: SecureRandom.hex(24), updated_at: Time.current)
    say_out(token)
  end

  # Password, sessions, recovery, key and notices. The e-mail leaves the account,
  # so "forgot my password" finds nobody.
  def close_account(user)
    [NotificationSetting, TeamMember, InboxMember, NotificationSubscription].each { |model| model.where(user_id: user.id).find_each(&:destroy!) }
    ConversationParticipant.where(user_id: user.id).delete_all
    UserSession.where(user_id: user.id).delete_all
    AccountUser.where(user_id: user.id).find_each(&:destroy!)
    AccessToken.where(owner: user).update_all(token: SecureRandom.hex(32))
    email = "saiu-#{user.id}@equipe.invalid"
    user.update_columns(email: email, uid: email, encrypted_password: Devise::Encryptor.digest(User, SecureRandom.hex(36)), tokens: {},
                        pubsub_token: SecureRandom.hex(24), reset_password_token: nil, reset_password_sent_at: nil, confirmation_token: nil,
                        unconfirmed_email: nil, updated_at: Time.current)
  end
  # rubocop:enable Rails/SkipsModelValidations

  # The open screen of who just lost the access goes to the sign-in page.
  def say_out(token)
    ActionCable.server.broadcast(token, { event: 'rotta_team.out', data: { account_id: @account.id } })
  end
end
