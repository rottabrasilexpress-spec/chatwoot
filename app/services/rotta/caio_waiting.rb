# Tells Caio on his own WhatsApp who is still waiting for him and for how long
# (Kelvin, 28/12/2026): the clients in Caio Atenção nobody of the team answered.
#
# A client is told after one hour, after four hours and then every morning until
# somebody answers. Everybody due in the same round goes in the same message, so
# his phone does not ring once per client.
class Rotta::CaioWaiting
  KEY = 'caio_waiting'.freeze
  LEVELS = { 1 => 1.hour, 2 => 4.hours }.freeze
  MORNING = 8
  OPEN_HOURS = (MORNING...20)
  # A long message closes itself behind "ler mais".
  PER_MESSAGE = 8
  STAGES_OUT = %w[arquivado arquivados finalizados].freeze

  Notice = Rotta::AutomaticLabels::ClosingNotice
  Client = Struct.new(:conversation, :since, :category, :reason, :excerpt, :keys)

  def initialize(account, http_client: HTTParty, now: Time.current)
    @account = account
    @http_client = http_client
    @now = now
  end

  def call
    return unless OPEN_HOURS.cover?(local.hour)

    ordered(waiting.select { |client| due?(client) }).each_slice(PER_MESSAGE) { |group| deliver(group) }
  end

  # Who waits for a person of the team, the longest wait first.
  def waiting
    @account.conversations.where('conversations.cached_label_list ~* ?', 'caio.{0,3}aten').includes(:contact)
            .filter_map { |conversation| client_of(conversation) }.sort_by(&:since)
  end

  # Who wants to close comes first.
  def ordered(clients)
    clients.partition { |client| closing?(client) }.flatten(1)
  end

  def text(group)
    [title(group), *group.map { |client| card(client) }, '🙏 *Toque no link e responda pelo chat. O cliente sai desta lista assim que você responder.*'].join("\n\n")
  end

  # "1 dia, 4 h e 12 min"
  def self.duration(seconds)
    minutes = (seconds / 60).to_i
    days, minutes = minutes.divmod(1440)
    hours, minutes = minutes.divmod(60)
    parts = [(days.positive? ? "#{days} #{days == 1 ? 'dia' : 'dias'}" : nil), (hours.positive? ? "#{hours} h" : nil),
             (minutes.positive? ? "#{minutes} min" : nil)].compact
    return 'menos de 1 min' if parts.empty?

    parts.many? ? "#{parts[0..-2].join(', ')} e #{parts.last}" : parts.first
  end

  private

  def local
    @local ||= @now.in_time_zone(RottaPickup::TIME_ZONE)
  end

  def client_of(conversation)
    person = Rotta::PersonNeeded.new(conversation)
    return unless person.pending?
    return if conversation.label_list.any? { |label| STAGES_OUT.include?(Rotta::PersonNeeded.canonical(label)) }

    info = person.info
    since = moment(info['waiting_since']) || moment(info['applied_at'])
    # Answered seconds ago: the notice is about to leave by itself.
    return if since.nil? || person.reply

    Client.new(conversation, since, info['category'], info['reason'], info['excerpt'])
  rescue StandardError => e
    Rails.logger.warn("[Rotta::CaioWaiting] conversation=#{conversation.id} error=#{e.class}")
    nil
  end

  def moment(value)
    Time.zone.parse(value.to_s)
  rescue ArgumentError
    nil
  end

  # One key for each step of the wait and one for each morning.
  def due?(client)
    level = LEVELS.select { |_, time| client.since <= @now - time }.keys.max
    return false unless level

    base = "#{client.conversation.id}:#{KEY}:#{client.since.to_i}"
    step = "#{base}:#{level}"
    today = "#{base}:#{local.to_date}"
    known = @account.rotta_automatic_label_logs.where(event_key: [step, today]).pluck(:event_key)
    client.keys = [step, today] - known
    known.exclude?(step) || (local.hour == MORNING && known.exclude?(today))
  end

  def deliver(group)
    logs = group.flat_map { |client| client.keys.map { |key| record(client, key) } }
    response = send_text(text(group))
    return finish(logs, 'applied') if response.success?

    # Nothing was delivered: the next round tries again.
    Rails.logger.warn("[Rotta::CaioWaiting] Uazapi HTTP #{response.code}")
    logs.each(&:destroy!)
  rescue Net::ReadTimeout, EOFError, Errno::ECONNRESET => e
    # It may have been delivered: sending again could tell him twice.
    finish(logs, 'unconfirmed', e.class.name)
  rescue StandardError
    Array(logs).each(&:destroy!)
    raise
  end

  def finish(logs, status, error = nil)
    logs.each { |log| log.update!(status: status, error_message: error) }
  end

  def record(client, key)
    RottaAutomaticLabelLog.create!(account: @account, conversation: client.conversation, automation_key: KEY, event_key: key, status: 'sending',
                                   metadata: { 'reason' => client.category, 'since' => client.since.iso8601 }.compact)
  end

  def send_text(content)
    @http_client.post("#{Notice.base_url}/send/text", headers: Notice.headers, timeout: Notice::TIMEOUT_SECONDS,
                                                      body: { number: Notice.phone, text: content, linkPreview: false, track_source: 'chatwoot',
                                                              track_id: "waiting-#{@now.to_i}" }.to_json)
  end

  def closing?(client)
    Notice::CANDIDATES.include?(client.category)
  end

  def title(group)
    return "⏰ *CAIO, #{plain(name_of(group.first)).upcase} ESTÁ ESPERANDO VOCÊ*" if group.one?

    "⏰ *CAIO, #{group.size} CLIENTES ESTÃO ESPERANDO VOCÊ*"
  end

  def card(client)
    conversation = client.conversation
    [
      "#{closing?(client) ? '🤝' : '👤'} *#{plain(name_of(client))}*",
      "⏳ Esperando há *#{self.class.duration(@now - client.since)}*",
      "📌 #{plain(client.reason.presence || 'A equipe marcou para você')}",
      ("🏷️ #{stages(conversation)}" if stages(conversation).present?),
      ("💬 _“#{plain(client.excerpt).first(140)}”_" if plain(client.excerpt).present?),
      "👉 #{Notice.chat_link(conversation)}"
    ].compact.join("\n")
  end

  def name_of(client)
    client.conversation.contact&.name.presence || 'Cliente'
  end

  def stages(conversation)
    labels = conversation.label_list.map { |label| Rotta::PersonNeeded.canonical(label) } - [Rotta::PersonNeeded::LABEL]
    labels.map { |label| Notice::LABEL_TITLES[label] || label.tr('-', ' ').capitalize }.uniq.join(', ')
  end

  # What the client wrote cannot break the bold and italic of the message.
  def plain(value)
    value.to_s.gsub(/[*_~`]/, '').squish
  end
end
