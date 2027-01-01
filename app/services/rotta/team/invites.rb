# How somebody joins the team: a lead types only the WhatsApp, the person gets a
# link for one use, fills in name, e-mail and password, proves the number with a
# code, and waits. Nobody enters before a lead approves.
class Rotta::Team::Invites
  class Error < StandardError
    attr_reader :code, :status

    def initialize(code, message, status = :unprocessable_entity)
      @code = code
      @status = status
      super(message)
    end
  end

  LASTS = 48.hours
  CODE_LASTS = 10.minutes
  ATTEMPTS = 5
  CODES = 5
  WAIT = 60
  DEAD = 'Este convite não vale mais. Peça um novo à equipe.'.freeze

  class << self
    def fail!(code, message, status = :unprocessable_entity)
      raise Error.new(code, message, status)
    end

    # "11 99999-9999", without the country.
    def national(value)
      value.to_s.gsub(/\D/, '').sub(/\A55(?=\d{10,11}\z)/, '')
    end

    def same?(one, other)
      key = Rotta::Team::Redaction.phone_key(one)
      key.present? && key == Rotta::Team::Redaction.phone_key(other)
    end

    def seal(text, use)
      OpenSSL::HMAC.hexdigest('SHA256', Rails.application.secret_key_base, "rotta-team-#{use}:#{text}")
    end

    def home
      ENV['FRONTEND_URL'].to_s.chomp('/')
    end

    # The secret goes after the "#": the browser does not send it with the address,
    # so it is in no log.
    def link(token)
      "#{home}/equipe/entrar##{token}"
    end

    def masked(phone)
      "(#{phone[0, 2]}) #{phone[2]}••••-#{phone[-4..]}"
    end
  end

  delegate :fail!, :national, :same?, :seal, :masked, to: :class

  def initialize(account, lead: nil)
    @account = account
    @lead = lead
  end

  def list
    invites = RottaTeamInvite.where(account: @account).open.order(Arel.sql("(status = 'asked') DESC, created_at DESC"))
    invites.map do |invite|
      { id: invite.id, phone: invite.phone, status: invite.expired? ? 'expired' : invite.status, delivery: invite.delivery, opened: invite.opened_at.present?,
        name: invite.name, email: invite.email, expires_at: invite.expires_at.iso8601, asked_at: invite.asked_at&.iso8601 }
    end
  end

  def invite!(number)
    phone = national(number)
    fail!('phone', 'Confira o WhatsApp: use DDD e o número com 9 dígitos.') unless phone.match?(/\A[1-9][1-9]9\d{8}\z/)
    fail!('phone', 'Este número já é da empresa.') if Rotta::Team::Redaction.lead_phone?(phone)
    fail!('in_team', 'Esta pessoa já está na equipe.') if RottaTeamMember.active.where(account: @account).pluck(:phone).any? { |known| same?(known, phone) }
    fail!('invited', 'Já existe um convite aberto para este número.', :conflict) if RottaTeamInvite.where(account: @account).open.pluck(:phone).any? { |known| same?(known, phone) }

    token = SecureRandom.urlsafe_base64(32)
    invite = RottaTeamInvite.create!(account: @account, phone: phone, mark: seal(token, 'link'), created_by_id: @lead.id, expires_at: LASTS.from_now)
    tell(invite, 'invite', token)
  rescue ActiveRecord::RecordNotUnique
    fail!('invited', 'Já existe um convite aberto para este número.', :conflict)
  end

  # A new link: the one before stops working at once.
  def resend!(id)
    token = SecureRandom.urlsafe_base64(32)
    change!(id, %w[sent code]) do |invite|
      invite.update!(mark: seal(token, 'link'), status: 'sent', delivery: 'sending', created_by_id: @lead.id, expires_at: LASTS.from_now, opened_at: nil,
                     password_digest: nil, code_mark: nil, code_at: nil, attempts: 0, codes: 0)
      tell(invite, 'invite', token)
    end
  end

  def cancel!(id)
    close!(id, %w[sent code], 'canceled')
  end

  def refuse!(id)
    close!(id, %w[asked], 'refused')
  end

  def approve!(id)
    change!(id, %w[asked]) do |invite|
      fail!('email', 'Este e-mail já tem conta no chat. Recuse e convide de novo.', :conflict) if User.from_email(invite.email)
      user = create_user(invite)
      RottaTeamMember.create!(account: @account, user: user, phone: invite.phone, approved_by_id: @lead.id)
      AccountUser.create!(account: @account, user: user, role: :agent, inviter: @lead)
      whatsapp_inboxes.each { |inbox| InboxMember.create!(inbox: inbox, user: user) }
      invite.update!(status: 'approved', password_digest: nil, code_mark: nil, decided_by_id: @lead.id, decided_at: Time.current, user_id: user.id)
      tell(invite, 'welcome')
    end
  end

  # ---------- the page of who was invited ----------
  def self.visit(token, input)
    invite = token.to_s.match?(/\A[\w-]{43}\z/) ? RottaTeamInvite.find_by(mark: seal(token, 'link')) : nil
    fail!('dead', DEAD, :gone) if invite.nil? || %w[canceled refused].include?(invite.status)
    fail!('dead', 'Este convite venceu. Peça um novo à equipe.', :gone) if invite.expired?

    new(invite.account).step(invite, input)
  end

  def step(invite, input)
    case input['step'].to_s
    when 'see' then invite.update_columns(opened_at: Time.current) if invite.opened_at.nil? # rubocop:disable Rails/SkipsModelValidations
    when 'data' then fill!(invite, input)
    when 'code' then confirm!(invite, input['code'])
    when 'back' then RottaTeamInvite.where(id: invite.id, status: 'code').update_all(status: 'sent', code_mark: nil, password_digest: nil) # rubocop:disable Rails/SkipsModelValidations
    else fail!('unknown', 'Pedido inválido.')
    end
    card(invite.reload)
  end

  def text(invite, kind, secret = nil)
    first = invite.name.to_s.split.first
    case kind
    when 'invite'
      "👋 *Você foi convidado para a equipe da Rotta Brasil Express!*\n\nÉ para atender os nossos clientes pelo RottaChat.\n\n" \
      "1️⃣ Toque no link abaixo\n2️⃣ Preencha seu nome, seu e-mail e crie uma senha\n3️⃣ Digite o código que vai chegar aqui\n\n" \
      "🔗 #{self.class.link(secret)}\n\nO link é só seu e vale por 48 horas."
    when 'code'
      "🔐 Seu código do RottaChat é *#{secret}*\n\nEle vale por 10 minutos. Não passe este código para ninguém, nem para alguém da equipe."
    when 'asked'
      "🙋 *#{invite.name} quer entrar na equipe*\n\n📱 #{masked(invite.phone)}\n✉️ #{invite.email}\n\nO número já foi confirmado. Falta só aprovar em *Equipe > Convites*."
    when 'welcome'
      "🎉 *Seu acesso foi liberado, #{first}!*\n\n🔗 *Entrar:* #{self.class.home}/app/login\n✉️ *E-mail:* #{invite.email}\n🔑 *Senha:* a que você criou no cadastro\n\nBom trabalho! 🚚"
    end
  end

  private

  def change!(id, from)
    RottaTeamInvite.transaction do
      invite = RottaTeamInvite.lock.find_by(id: id, account: @account)
      fail!('moved', 'Este convite já mudou. Atualize a tela.', :conflict) unless invite && from.include?(invite.status)
      yield invite
    end
  end

  def close!(id, from, status)
    change!(id, from) { |invite| invite.update!(status: status, password_digest: nil, code_mark: nil, decided_by_id: @lead.id, decided_at: Time.current) }
  end

  # The password the person chose is only known by its digest.
  def create_user(invite)
    throwaway = "Aa1!#{SecureRandom.urlsafe_base64(24)}"
    user = User.new(name: invite.name, email: invite.email, password: throwaway, password_confirmation: throwaway)
    user.skip_confirmation!
    user.save!
    user.update_columns(encrypted_password: invite.password_digest) # rubocop:disable Rails/SkipsModelValidations
    user
  end

  # The e-mail of the company is not for the agents.
  def whatsapp_inboxes
    @account.inboxes.where(channel_type: %w[Channel::Api Channel::Whatsapp])
  end

  def fill!(invite, input)
    name = input['name'].to_s.gsub(/[[:cntrl:]*_~`<>]/, ' ').squish
    email = input['email'].to_s.strip.downcase
    password = input['password'].to_s
    check_name(name)
    check_email(invite, email)
    check_password(password, name, email)
    number = format('%06d', SecureRandom.random_number(1_000_000))
    invite.with_lock do
      fail!('moved', 'Seus dados já foram enviados.', :conflict) unless %w[sent code].include?(invite.status)
      fail!('slow', 'Espere um minuto para pedir outro código.', :too_many_requests) if invite.code_at && invite.code_at > WAIT.seconds.ago
      fail!('slow', 'Você já pediu muitos códigos. Peça um convite novo.', :too_many_requests) if invite.codes >= CODES
      invite.update!(status: 'code', name: name, email: email, password_digest: Devise::Encryptor.digest(User, password),
                     code_mark: seal("#{invite.id}:#{number}", 'code'), code_at: Time.current, attempts: 0, codes: invite.codes + 1)
      tell(invite, 'code', number)
    end
  end

  def plain(text)
    I18n.transliterate(text.to_s).downcase.squish
  end

  def check_name(name)
    fail!('name', 'Escreva seu nome e sobrenome.') unless name.length.between?(5, 60) && name.split.length >= 2
    taken = @account.administrators.pluck(:name).map { |known| plain(known) }
    fail!('name', 'Use o seu próprio nome.') if plain(name).include?('rotta') || taken.include?(plain(name))
  end

  def check_email(invite, email)
    fail!('email', 'Confira o e-mail.') unless email.length <= 120 && email.match?(/\A[^\s@<>"']+@[a-z0-9-]+(\.[a-z0-9-]+)*\.[a-z]{2,}\z/)
    busy = User.from_email(email) || RottaTeamInvite.where(status: 'asked', email: email).where.not(id: invite.id).exists?
    fail!('email', 'Este e-mail não pode ser usado. Tente outro.') if busy
  end

  def check_password(password, name, email)
    fail!('password', 'Use uma senha de 10 a 72 caracteres.') unless password.bytesize.between?(10, 72)
    mixed = [/[A-Z]/, /[a-z]/, /\d/, /[^A-Za-z0-9\s]/].all? { |part| password.match?(part) }
    fail!('password', 'Misture letra maiúscula, minúscula, número e símbolo.') unless mixed
    own = [email.split('@').first, *name.downcase.split].select { |word| word.length >= 4 }
    fail!('password', 'A senha não pode ter o seu nome nem o seu e-mail.') if own.any? { |word| password.downcase.include?(word) }
  end

  def confirm!(invite, number)
    problem = nil
    invite.with_lock do
      fail!('moved', 'Seus dados já foram enviados.', :conflict) unless invite.status == 'code'
      problem = code_problem(invite)
      next if problem

      if ActiveSupport::SecurityUtils.secure_compare(invite.code_mark, seal("#{invite.id}:#{number.to_s.gsub(/\D/, '')}", 'code'))
        invite.update!(status: 'asked', code_mark: nil, asked_at: Time.current)
        tell(invite, 'asked')
      else
        invite.update!(attempts: invite.attempts + 1)
        problem = invite.attempts >= ATTEMPTS ? 'Muitas tentativas. Peça outro código.' : 'Código errado. Confira no WhatsApp.'
      end
    end
    fail!('code', problem) if problem
  end

  def code_problem(invite)
    return 'Este código venceu. Peça outro.' if invite.code_mark.nil? || invite.code_at < CODE_LASTS.ago

    'Muitas tentativas. Peça outro código.' if invite.attempts >= ATTEMPTS
  end

  def card(invite)
    wait = invite.status == 'code' && invite.code_at ? [(invite.code_at + WAIT - Time.current).ceil, 0].max : nil
    { status: invite.status, phone: masked(invite.phone), name: invite.name, email: invite.email, wait: wait,
      enter: invite.status == 'approved' ? "#{self.class.home}/app/login" : nil }.compact
  end

  # The link and the code wait in the queue encrypted.
  def tell(invite, kind, secret = nil)
    locked = secret && Rotta::TeamInviteJob.lock(secret)
    ActiveRecord.after_all_transactions_commit { Rotta::TeamInviteJob.perform_later(invite.id, kind, locked) }
  end
end
