# "Equipe": who works here and the role of each one. See Rotta::Team.
class Api::V1::Accounts::RottaTeamController < Api::V1::Accounts::BaseController
  def show
    membership = Current.account_user
    return head :forbidden unless Rotta::Team.lead?(membership)

    render json: { role: Rotta::Team.role(membership), people: Rotta::Team.people(Current.account, membership) }
  end

  # What the menu asks when the chat opens: no role, no button.
  def me
    render json: { role: Rotta::Team.role(Current.account_user) }
  end
end
