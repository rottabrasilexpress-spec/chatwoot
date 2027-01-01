# The page of who was invited to the team. No account yet: the link of the invite
# is the only key. See Rotta::Team::Invites.
class RottaTeamEntryController < ActionController::API
  PAGE = Rails.root.join('app/services/rotta/team/entry_page.html')
  TRIES = 60
  WINDOW = 10.minutes

  before_action :private_page

  rescue_from Rotta::Team::Invites::Error do |error|
    render json: { error: error.message, code: error.code }, status: error.status
  end

  def page
    nonce = SecureRandom.base64(18)
    response.headers['Content-Security-Policy'] =
      "default-src 'none'; script-src 'nonce-#{nonce}'; style-src 'nonce-#{nonce}'; img-src 'self'; connect-src 'self'; " \
      "base-uri 'none'; form-action 'none'; frame-ancestors 'none'"
    render body: PAGE.read.gsub('__NONCE__', nonce), content_type: 'text/html; charset=utf-8'
  end

  def step
    return head :forbidden unless request.headers['Origin'].to_s == Rotta::Team::Invites.home && request.media_type == 'application/json'

    slow_down!
    input = params.permit(:invite, :step, :name, :email, :password, :code)
    render json: Rotta::Team::Invites.visit(input[:invite], input)
  end

  private

  def private_page
    response.headers.merge!('Cache-Control' => 'no-store', 'Referrer-Policy' => 'no-referrer', 'X-Robots-Tag' => 'noindex, nofollow',
                            'X-Frame-Options' => 'DENY', 'X-Content-Type-Options' => 'nosniff')
  end

  def slow_down!
    key = "rotta_team:entry:#{Digest::SHA256.hexdigest(request.remote_ip.to_s).first(24)}"
    tries = Redis::Alfred.incr(key)
    Redis::Alfred.expire(key, WINDOW.to_i) if tries == 1
    Rotta::Team::Invites.fail!('slow', 'Muitas tentativas. Espere alguns minutos e tente de novo.', :too_many_requests) if tries > TRIES
  end
end
