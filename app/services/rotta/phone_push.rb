# The notice on the phone (and on the computer) of who installed the chat as an
# app. Our conversations have no assigned agent, so Chatwoot's own notices never
# leave. Each person chooses, in ui_settings['rotta_push']:
#   person (default): the client waits for somebody of the team;
#   all: every message of a client;
#   off: none.
class Rotta::PhonePush
  KEY = 'rotta_push'.freeze
  MODES = %w[person all off].freeze
  # Balloons sent in a row become one notice, with the last ones in it.
  WAIT = 6.seconds
  TOGETHER = 2.minutes
  LINES = 3
  # Messages brought later by the reconciliation are not news.
  STALE = 10.minutes
  LIFE = 4.hours
  ACCOUNT_ENV = 'ROTTABRASIL_CHATWOOT_ACCOUNT_ID'.freeze
  MEDIA = { 'image' => '📷 Foto', 'audio' => '🎤 Áudio', 'video' => '🎬 Vídeo', 'file' => '📄 Documento',
            'location' => '📍 Localização', 'contact' => '👤 Contato' }.freeze

  class << self
    def mode(user)
      value = user.ui_settings.to_h[KEY].to_s
      MODES.include?(value) ? value : MODES.first
    end

    def schedule(message)
      return unless message.incoming? && !message.private? && ours?(message.account_id)

      Rotta::PhonePushJob.set(wait: WAIT).perform_later('message', message.id)
    end

    # Right after "Caio Atenção" enters: the reason is saved with the label.
    def schedule_person(conversation, previous, current)
      return unless ours?(conversation.account_id)
      return if Rotta::PersonNeeded.label?(previous) || !Rotta::PersonNeeded.label?(current)

      Rotta::PhonePushJob.set(wait: 3.seconds).perform_later('person', conversation.id)
    end

    def ours?(account_id)
      account_id == ENV.fetch(ACCOUNT_ENV, '1').to_i
    end
  end

  def message(message)
    @conversation = message.conversation
    return if @conversation.nil? || email? || message.created_at < STALE.ago || newer?(message)

    modes = waits_for_person?(message) ? %w[person all] : %w[all]
    deliver(modes, title: name, body: text_until(message))
  end

  def person(conversation)
    @conversation = conversation
    needed = Rotta::PersonNeeded.new(conversation)
    return if email? || !needed.pending?

    deliver(%w[person all], title: "#{name} precisa de uma pessoa", body: needed.info['reason'].presence || 'Abra a conversa para responder.')
  end

  # Somebody of the team reported something: only the master is told.
  def report(notice)
    account = Account.find_by(id: notice['account_id'])
    master = account && Rotta::Team.master_of(account)
    return if master.nil? || self.class.mode(master) == 'off'

    payload = { title: "#{notice['by']} enviou um relato", body: notice['message'].to_s.first(240), tag: "relato-#{notice['number']}",
                url: "/app/accounts/#{account.id}/dashboard?painel=relatos" }
    master.notification_subscriptions.select(&:browser_push?).each { |subscription| send_to(subscription, payload) }
  end

  # "Comunicado" of the master or the manager, to who has to read it.
  def announcement(item)
    payload = { title: "Comunicado: #{item.title}".first(80), body: item.body.to_s.squish.first(240), tag: "comunicado-#{item.id}",
                url: "/app/accounts/#{item.account_id}/dashboard" }
    item.receipts.where(read_at: nil).includes(user: :notification_subscriptions).find_each do |row|
      next if self.class.mode(row.user) == 'off'

      row.user.notification_subscriptions.select(&:browser_push?).each { |subscription| send_to(subscription, payload) }
    end
  end

  # "Enviar um aviso de teste": only to the device that asked. Tells whether the
  # push service took it.
  def test(user, endpoint)
    subscription = user.notification_subscriptions.browser_push.find_by(identifier: endpoint)
    return false unless subscription

    send_to(subscription, { title: 'Avisos ligados', body: 'É assim que as mensagens dos clientes vão chegar.', tag: 'rotta-teste', url: '/app' })
  end

  private

  def email?
    @conversation.inbox.email?
  end

  def newer?(message)
    spoken.where(message_type: :incoming).exists?(['messages.id > ?', message.id])
  end

  # Somebody of the team was the last to write, or the notice "Precisa de uma
  # pessoa" is on. Otherwise Isabela is taking care of it.
  def waits_for_person?(message)
    return true if Rotta::PersonNeeded.new(@conversation).pending?

    last = spoken.where(message_type: :outgoing).where('messages.id < ?', message.id).reorder(id: :desc).first
    last.present? && Rotta::Calendar::DateWatch.by_team?(last)
  end

  def spoken
    @conversation.messages.where(private: false).where.not(status: :failed)
  end

  def name
    @conversation.contact&.name.presence || 'Cliente'
  end

  def text_until(message)
    rows = spoken.where(message_type: :incoming).where('messages.id <= ? AND messages.created_at > ?', message.id, message.created_at - TOGETHER)
    rows.reorder(id: :desc).limit(LINES).to_a.reverse.map { |item| line(item) }.join("\n").first(240)
  end

  def line(message)
    message.content.to_s.squish.presence || MEDIA[message.attachments.first&.file_type.to_s] || 'Nova mensagem'
  end

  def deliver(modes, title:, body:)
    # The same tag: a new notice of the conversation takes the place of the old.
    payload = { title: title.first(80), body: body.first(240), tag: "conversa-#{@conversation.display_id}",
                url: "/app/accounts/#{@conversation.account_id}/conversations/#{@conversation.display_id}" }
    people(modes).each do |user|
      user.notification_subscriptions.select(&:browser_push?).each { |subscription| send_to(subscription, payload) }
    end
  end

  def people(modes)
    account = @conversation.account
    account.account_users.includes(user: :notification_subscriptions).filter_map do |membership|
      user = membership.user
      next if user.notification_subscriptions.none?(&:browser_push?) || modes.exclude?(self.class.mode(user))

      user if ConversationPolicy.new({ user: user, account: account, account_user: membership }, @conversation).show?
    end
  end

  def send_to(subscription, payload)
    keys = subscription.subscription_attributes
    WebPush.payload_send(
      message: JSON.generate(payload), endpoint: keys['endpoint'], p256dh: keys['p256dh'], auth: keys['auth'],
      vapid: { subject: ENV.fetch('FRONTEND_URL', 'https://atendimento.via-cargo.com'), public_key: VapidService.public_key, private_key: VapidService.private_key },
      ttl: LIFE.to_i, urgency: 'high', ssl_timeout: 5, open_timeout: 5, read_timeout: 5
    )
    true
  rescue WebPush::ExpiredSubscription, WebPush::InvalidSubscription, WebPush::Unauthorized
    # The app was removed from that phone, or the notices were turned off there.
    subscription.destroy!
    false
  rescue StandardError => e
    Rails.logger.warn("[Rotta::PhonePush] subscription=#{subscription.id} #{e.class}")
    false
  end
end
