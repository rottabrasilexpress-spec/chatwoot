# Who is who in the company. The rule lives here: the screen only follows it.
#   master   Kelvin: sees everything, and is the one the team's reports go to.
#   manager  Caio: runs the operation. Does not see the master's presence.
#   agent    an ordinary account of the chat.
# An administrator who is none of them keeps the access they have, without a role.
module Rotta::Team
  MASTER_ID = 1
  MANAGER_IDS = [2].freeze
  ROLES = { master: 'Master', manager: 'Gerente', agent: 'Atendente' }.freeze

  module_function

  def role(membership)
    return if membership.nil?
    return (:master if membership.administrator?) if membership.user_id == MASTER_ID
    return :manager if MANAGER_IDS.include?(membership.user_id) && membership.administrator?

    :agent if membership.agent?
  end

  def master?(membership)
    role(membership) == :master
  end

  def lead?(membership)
    %i[master manager].include?(role(membership))
  end

  def master_of(account)
    membership = account.account_users.find_by(user_id: MASTER_ID)
    membership.user if master?(membership)
  end

  # Everybody of the company, as this person may see them.
  def people(account, viewer)
    online = OnlineStatusTracker.get_available_users(account.id).to_h.reject { |_, status| status == 'offline' }.keys.map(&:to_i)
    rows = account.account_users.includes(user: { avatar_attachment: :blob }).map { |membership| person(membership, viewer, online) }
    rows.sort_by { |row| [ROLES.keys.index(row[:role]) || ROLES.size, row[:name].to_s.downcase] }
  end

  def person(membership, viewer, online)
    user = membership.user
    row = { id: user.id, name: user.available_name, email: user.email, photo: user.avatar_url.presence, role: role(membership), me: user.id == viewer.user_id }
    return row.merge(hidden: true) if row[:role] == :master && !master?(viewer)

    row.merge(online: online.include?(user.id), seen_at: membership.active_at&.iso8601)
  end
end
