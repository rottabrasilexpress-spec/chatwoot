# "Comunicados" of the window Equipe. See Rotta::Announcements.
class Api::V1::Accounts::RottaAnnouncementsController < Api::V1::Accounts::BaseController
  before_action :ensure_lead, only: [:index, :create]

  rescue_from Rotta::Announcements::Error do |error|
    render json: { error: error.message }, status: :unprocessable_entity
  end

  def index
    render json: { sent: announcements.sent, audience: audience }
  end

  def create
    to = params[:to].is_a?(Array) ? params[:to] : params[:to].to_s
    announcements.send!(request_id: params[:request_id], kind: params[:kind], title: params[:title], body: params[:body], to: to)
    render json: { sent: announcements.sent, audience: audience }, status: :created
  end

  # What this person still has to read.
  def pending
    render json: { announcements: announcements.pending }
  end

  def read
    announcements.read!(params[:id])
    head :no_content
  end

  private

  def announcements
    @announcements ||= Rotta::Announcements.new(Current.account, Current.account_user)
  end

  def audience
    announcements.audience.map { |user| { id: user.id, name: user.available_name, photo: user.avatar_url.presence } }
  end

  def ensure_lead
    head :forbidden unless Rotta::Team.lead?(Current.account_user)
  end
end
