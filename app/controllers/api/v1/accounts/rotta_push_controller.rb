# "Enviar um aviso de teste", in the window "Instalar o app".
class Api::V1::Accounts::RottaPushController < Api::V1::Accounts::BaseController
  def test
    sent = Rotta::PhonePush.new.test(current_user, params.require(:endpoint).to_s)
    # 424, not 502: the proxy throws the message away with a 502.
    render json: { sent: sent }, status: sent ? :ok : :failed_dependency
  end
end
