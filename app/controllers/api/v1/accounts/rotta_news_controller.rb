# "Novidades": which update each person of the team has already gone through.
# Only for the developer, who is the one that has to know if somebody missed it.
class Api::V1::Accounts::RottaNewsController < Api::V1::Accounts::BaseController
  DEVELOPER_ID = 1
  SEEN = 'rotta_news_seen'.freeze

  def readers
    return head :forbidden unless current_user.id == DEVELOPER_ID

    people = Current.account.users.where.not(id: DEVELOPER_ID).order(:name)
    render json: { readers: people.map { |user| { id: user.id, name: user.available_name, seen: user.ui_settings.to_h[SEEN] } } }
  end
end
