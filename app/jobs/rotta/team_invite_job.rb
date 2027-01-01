# Sends one message of an invite. See Rotta::Team::Invites.
class Rotta::TeamInviteJob < ApplicationJob
  queue_as :critical
  self.log_arguments = false
  TIMEOUT_SECONDS = 15

  def self.safe
    ActiveSupport::MessageEncryptor.new(Rails.application.key_generator.generate_key('rotta-team-invite', 32))
  end

  def self.lock(secret)
    safe.encrypt_and_sign(secret, expires_in: 15.minutes)
  end

  def perform(id, kind, locked = nil)
    invite = RottaTeamInvite.find_by(id: id)
    secret = locked && self.class.safe.decrypt_and_verify(locked)
    return if invite.nil? || (locked && secret.nil?) || !current?(invite, kind, secret)

    quiet_assistant(invite) if kind == 'invite'
    numbers = kind == 'asked' ? Rotta::Team::Redaction::LEAD_PHONES : ["55#{invite.phone}"]
    message = Rotta::Team::Invites.new(invite.account).text(invite, kind, secret)
    sent = numbers.map { |number| deliver(number, message, "team-#{invite.id}-#{kind}") }.all?
    record(invite, kind, sent ? 'sent' : 'failed')
  rescue Net::ReadTimeout, EOFError, Errno::ECONNRESET
    # It may have gone out: the screen offers to send again, nothing repeats alone.
    record(invite, kind, 'unsure')
  rescue StandardError => e
    Rails.logger.warn("[RottaTeamInvite] #{kind} #{e.class}")
    record(invite, kind, 'failed')
  end

  private

  # A newer link or code already took the place of this one.
  def current?(invite, kind, secret)
    seal = Rotta::Team::Invites.method(:seal)
    case kind
    when 'invite' then invite.mark == seal.call(secret, 'link')
    when 'code' then invite.code_mark == seal.call("#{invite.id}:#{secret}", 'code')
    when 'asked' then invite.status == 'asked'
    else true
    end
  end

  def record(invite, kind, state)
    invite&.update_columns(delivery: state) if kind == 'invite' # rubocop:disable Rails/SkipsModelValidations
  end

  def deliver(number, message, track)
    base = ENV.fetch('ROTTABRASIL_UAZAPI_BASE_URL', 'https://transportadoras.uazapi.com').delete_suffix('/')
    token = ENV['ROTTABRASIL_UAZAPI_TOKEN'].presence || ENV['ROTTABRASIL_UAZAPI_INSTANCE_TOKEN'].presence
    response = HTTParty.post("#{base}/send/text", headers: { 'Content-Type' => 'application/json', 'token' => token }, timeout: TIMEOUT_SECONDS,
                                                  body: { number: number, text: message, linkPreview: false, track_source: 'chatwoot', track_id: track }.to_json)
    response.success?
  end

  # Before the first message the AI stops answering this number: it is somebody of
  # the team, not a customer.
  def quiet_assistant(invite)
    contact = invite.account.contacts.where('phone_number LIKE ?', "%#{invite.phone[-8..]}").find { |known| Rotta::Team::Invites.same?(known.phone_number, invite.phone) }
    conversation = contact&.conversations&.order(:id)&.last
    jid = conversation && RottaAiStatus::RemoteJid.for(conversation)
    return unless jid

    RottaAiStatus::PauseClient.new.set(conversation_id: conversation.display_id, remote_jid: jid, state: 'blocked', request_id: SecureRandom.uuid)
  rescue RottaAiStatus::PauseClient::Error => e
    Rails.logger.warn("[RottaTeamInvite] assistant #{e.message}")
  end
end
