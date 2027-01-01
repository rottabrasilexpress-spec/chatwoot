# "Equipe": who works here, what each one may do, who was invited and who left.
# See Rotta::Team.
class Api::V1::Accounts::RottaTeamController < Api::V1::Accounts::BaseController
  before_action :leads_only, except: [:me]
  before_action :no_store

  rescue_from Rotta::Team::Invites::Error do |error|
    render json: { error: error.message, code: error.code }, status: error.status
  end

  def show
    render_team
  end

  # What the menu asks when the chat opens: no role, no button.
  def me
    role = Rotta::Team.role(Current.account_user)
    can = role == :agent ? RottaTeamMember.active.find_by(user_id: Current.user.id)&.allowed : nil
    render json: { role: role, can: can }.compact
  end

  def invite
    service = Rotta::Team::Invites.new(Current.account, lead: Current.user)
    case params[:op].to_s
    when 'send' then service.invite!(params[:phone])
    when 'resend' then service.resend!(params[:id])
    when 'cancel' then service.cancel!(params[:id])
    when 'refuse' then service.refuse!(params[:id])
    when 'approve' then service.approve!(params[:id])
    else return head :unprocessable_entity
    end
    render_team
  end

  def member
    service = Rotta::Team::Management.new(Current.account, Current.user)
    case params[:op].to_s
    when 'permissions' then service.permissions!(params[:user_id], params.require(:permissions).to_unsafe_h)
    when 'pause' then service.pause!(params[:user_id], params[:paused] == true)
    when 'hours' then service.hours!(params[:user_id], params[:hours]&.to_unsafe_h)
    when 'disconnect' then service.disconnect!(params[:user_id])
    when 'dismiss' then service.dismiss!(params[:user_id], reason: params[:reason])
    else return head :unprocessable_entity
    end
    render_team
  end

  private

  def leads_only
    head :forbidden unless Rotta::Team.lead?(Current.account_user)
  end

  def no_store
    response.headers['Cache-Control'] = 'no-store'
  end

  def render_team
    membership = Current.account.account_users.find_by(user_id: Current.user.id)
    render json: { role: Rotta::Team.role(membership), people: Rotta::Team.people(Current.account, membership),
                   invites: Rotta::Team::Invites.new(Current.account).list, left: Rotta::Team.left(Current.account),
                   permissions: Rotta::Team::Access::PERMISSIONS.map { |key, rule| { key: key, group: rule[0], name: rule[2], about: rule[3] } } }
  end
end
