# "Integração" of who is signed in. See Rotta::Team::Training.
class Api::V1::Accounts::RottaTrainingController < Api::V1::Accounts::BaseController
  rescue_from Rotta::Team::Training::Error do |error|
    render json: { error: error.message, code: error.code }, status: error.status
  end

  def show
    render json: { training: training.state }
  end

  def update
    state = params[:finish] == true ? training.finish!(params[:score], params[:total]) : training.go!(params[:step], params[:done], params[:stats]&.to_unsafe_h)
    render json: { training: state }
  end

  private

  def training
    @training ||= Rotta::Team::Training.new(Current.account, Current.account_user)
  end
end
