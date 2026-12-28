# "Precisa de uma pessoa": the notice on the conversation of a client in Caio
# Atenção whom nobody of the team answered yet. It is not the label: the label
# stays, the notice leaves by itself with the first real answer of the team.
#
# Everything lives in additional_attributes['rotta_caio_attention'], next to why
# the label was applied: `answered` says who settled it. After that it only comes
# back when the client brings something the team did not deal with (came_back!).
class Rotta::PersonNeeded
  LABEL = 'caio-atencao'.freeze
  KEY = 'rotta_caio_attention'.freeze
  # The label leaves and returns when the labels are rewritten: same reason.
  RETURN_WINDOW = 10.minutes
  # Twice: WhatsApp takes a while to tell who wrote (the team or the assistant).
  CHECK_DELAYS = [5.seconds, 30.seconds].freeze
  # The team wrote (or closed the notice) this recently: it is talking with him.
  TALKING = 15.minutes
  # So what he writes waits this long for an answer before it is a new notice.
  RETURN_WAIT = 10.minutes
  REPLIES = 6
  RETURNS = 6
  CONTEXT_MESSAGES = 10
  SHORT_TEXT = 90
  # "Oi, bom dia! Só um momento, já verifico": nothing was answered yet.
  HOLD = /\A(?:(?:oi+|ola|opa|bom\ dia|boa\ (?:tarde|noite)|tudo\ bem|ok|certo|entendi|perfeito|combinado|obrigad[oa]|por\ favor|
              (?:so\ |me\ da\ |so\ me\ da\ )?(?:um|1)\ (?:momento|momentinho|minuto|minutinho|instante|segundo)(?:\ por\ favor)?|
              aguarde|aguarda|(?:ja|vou)\ (?:te\ |lhe\ )?(?:respondo|retorno|verifico|verificar|conferir|ver|confirmar|falo|chamo|retornar)
              (?:\ (?:aqui|isso|certinho|pra\ voce|para\ voce|ja|agora))*)\W*)+\z/x
  # How DateWatch.answer_of shows the message the team replied to.
  QUOTED = /\A\(em resposta a: “.*?”\)\s*/m

  Watch = Rotta::Calendar::DateWatch
  Classifier = Rotta::AutomaticLabels::HumanNeedClassifier

  class << self
    def canonical(label)
      I18n.transliterate(label.to_s).downcase.gsub(/[^a-z0-9]+/, '-').gsub(/^-|-$/, '').sub(/\A\d+-/, '')
    end

    def label?(labels)
      Array(labels).any? { |label| canonical(label) == LABEL }
    end

    # Before the labels are saved. A label added by hand (or by the n8n) brings no
    # reason: an old one, already settled or not, must not speak for it.
    def settle(attributes, previous, current, reason_given:, by: nil, now: Time.current)
      attributes = attributes.to_h
      info = attributes[KEY].to_h
      had = label?(previous)
      has = label?(current)
      return attributes if had == has

      if has
        return attributes if reason_given

        info = back_soon?(info, now) ? info.except('left_at') : { 'source' => 'manual', 'by' => by, 'applied_at' => now.iso8601 }.compact
      else
        info = info.merge('left_at' => now.iso8601)
      end
      attributes.merge(KEY => info)
    end

    def back_soon?(info, now)
      left = Time.zone.parse(info['left_at'].to_s)
      left.present? && left > now - RETURN_WINDOW
    rescue ArgumentError
      false
    end

    # `name`: "Nagila, bom dia" says as little as "bom dia".
    def hold?(text, name = nil)
      plain = plain_of(text.to_s.sub(QUOTED, ''))
      first = plain_of(name).split.first
      plain = plain.gsub(/\b#{first}\b/, ' ').squish if first
      plain.empty? || (plain.length <= SHORT_TEXT && plain.match?(HOLD))
    end

    private

    def plain_of(text)
      I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9]+/, ' ').strip
    end
  end

  def initialize(conversation, classifier: nil)
    @conversation = conversation
    @classifier = classifier
  end

  def label?
    self.class.label?(@conversation.label_list)
  end

  def info
    (@conversation.additional_attributes || {})[KEY].to_h
  end

  def answered?
    info['answered'].present?
  end

  def pending?
    label? && !answered?
  end

  # A new reason while the label is still there: the notice comes back.
  def renew!(reason)
    change! { |current| answered? ? reason : self.class.still_waiting(current, reason) }
  end

  # Another reason before anybody answered: the client waits since the first one.
  def self.still_waiting(current, reason)
    since = current['waiting_since'].presence || current['applied_at'].presence
    since ? reason.merge('waiting_since' => since) : reason
  end

  # The newest thing the team wrote since the reason, or nil.
  def reply
    replies.last
  end

  # The team answered: the notice leaves, nobody has to click. What the client
  # wrote after that answer is read apart.
  def check
    message = reply if pending?
    return :nothing unless message && answer!(message)

    later = written_after(message.created_at).last
    look_again(later) if later
    :answered
  end

  # The reason was settled and the client wrote again. `reason`: what the rules of
  # Caio Atenção found in the message, when they found something.
  def look_again(message, reason = nil)
    wait = talking? ? [message.created_at + RETURN_WAIT - Time.current, 0].max : 0
    Rotta::PersonReturnJob.set(wait: wait.seconds).perform_later(@conversation.id, message.id, reason)
  end

  # Runs for PersonReturnJob. The notice comes back only for something new that
  # nobody answered, never for the reason that was already settled.
  def came_back!(message_id, reason = nil)
    return :nothing unless label? && answered?
    return :nothing if info['answered']['seen'].to_i >= message_id.to_i

    written = written_after(settled_at)
    return :answered if written.none? { |item| item.id >= message_id.to_i }

    unless new_need?(written)
      change! { |current| answered? ? current.merge('answered' => current['answered'].merge('seen' => written.last.id)) : current }
      return :quiet
    end

    fresh = reason.presence || unanswered_reason(written.last)
    change! { |current| answered? ? fresh : current }
    :returned
  end

  # Somebody clicked "Já resolvi".
  def resolve!(user)
    change! do |current|
      current.merge('answered' => { 'at' => now, 'by' => user.name, 'by_id' => user.id, 'how' => 'pessoa' })
    end
  end

  # "Desfazer" right after the click. Only what a person closed comes back.
  def reopen!
    change! { |current| current.dig('answered', 'how') == 'pessoa' ? current.except('answered') : current }
  end

  private

  def classifier
    @classifier ||= Classifier.new
  end

  def now
    Time.current.iso8601
  end

  def answer!(message)
    person = message.sender&.name if message.content_attributes.to_h['uazapi_track_source'] == 'chatwoot-human'
    change!(only: info['applied_at']) do |current|
      current.merge('answered' => { 'at' => now, 'by' => person, 'message_id' => message.id, 'how' => 'resposta' }.compact)
    end
  end

  # Without the AI the client is shown: one notice too many is better than
  # somebody forgotten.
  def new_need?(written)
    classifier.returned_decision(return_context(written)).needed
  rescue Classifier::Error => e
    Rails.logger.warn("[Rotta::PersonNeeded] conversation=#{@conversation.id} #{e.message.first(160)}")
    true
  end

  def unanswered_reason(message)
    { 'category' => 'sem_resposta', 'reason' => Rotta::AutomaticLabels::CaioRules::CATEGORIES['sem_resposta'], 'source' => 'retorno',
      'message_id' => message.id, 'excerpt' => describe(message).to_s.first(240).presence, 'applied_at' => message.created_at.iso8601 }.compact
  end

  # The last time somebody of the team took care of it: an answer or a click.
  def settled_at
    clicked = info.dig('answered', 'how') == 'pessoa' ? Time.zone.parse(info['answered']['at'].to_s) : nil
    [clicked, last_reply&.created_at].compact.max || Time.zone.parse(info.dig('answered', 'at').to_s)
  end

  def talking?
    settled_at.present? && settled_at > TALKING.ago
  end

  def last_reply
    public_messages.where(message_type: :outgoing).reorder(id: :desc).limit(30).find { |item| Watch.by_team?(item) && !hold?(item) }
  end

  def written_after(time)
    public_messages.where(message_type: :incoming).where('messages.created_at > ?', time).reorder(id: :desc).limit(RETURNS).to_a.reverse
  end

  # `only`: the reason it was read for. Another one may have arrived meanwhile.
  def change!(only: false)
    changed = @conversation.with_lock do
      next false unless label?
      next false if only != false && (info['applied_at'] != only || answered?)

      attributes = (@conversation.additional_attributes || {}).deep_dup
      attributes[KEY] = yield(info).compact
      @conversation.update!(additional_attributes: attributes)
      true
    end
    broadcast if changed
    changed
  end

  def broadcast
    self.class.refresh_screens(@conversation)
  end

  # The labels stay the same, so the conversation does not tell the screens.
  def self.refresh_screens(conversation)
    account = conversation.account
    tokens = account.account_users.includes(:user).filter_map do |membership|
      user = membership.user
      user.pubsub_token if ConversationPolicy.new({ user: user, account: account, account_user: membership }, conversation).show?
    end
    # Inside somebody else's transaction the screens would read the old reason.
    job = Conversation.connection.open_transactions.zero? ? ActionCableBroadcastJob : ActionCableBroadcastJob.set(wait: 1.second)
    job.perform_later(tokens, Events::Types::CONVERSATION_UPDATED,
                                          { account_id: account.id, id: conversation.display_id })
  end

  def replies
    @replies ||= begin
      rows = public_messages.where(message_type: :outgoing).where('messages.id > ?', info['message_id'].to_i)
      rows = rows.where('messages.created_at > ?', since) if since
      rows.reorder(id: :desc).limit(30).to_a.reverse.select { |item| Watch.by_team?(item) && !hold?(item) }.last(REPLIES)
    end
  end

  def hold?(message)
    message.attachments.empty? && self.class.hold?(Watch.answer_of(message.content.to_s), @conversation.contact&.name)
  end

  # A label from before the reasons were kept has no date: what the team wrote
  # after the last client message is what counts.
  def since
    @since ||= if info['applied_at'].present?
                 Time.zone.parse(info['applied_at'])
               else
                 public_messages.where(message_type: :incoming).maximum(:created_at)
               end
  end

  def public_messages
    @conversation.messages.where(private: false).where.not(status: :failed)
  end

  def return_context(written)
    {
      reason: [info['reason'].presence || 'A equipe marcou este cliente para uma pessoa responder.', info['detail']].compact_blank.join(' '),
      settled: info.dig('answered', 'how') == 'pessoa' ? 'Uma pessoa da equipe marcou como resolvido.' : describe(last_reply),
      written: written.filter_map { |item| describe(item) },
      recent_messages: public_messages.where(message_type: %i[incoming outgoing]).reorder(id: :desc).limit(CONTEXT_MESSAGES)
                                      .to_a.reverse.filter_map { |item| spoken(item) }
    }
  end

  def spoken(item)
    text = describe(item)
    return unless text

    { role: item.incoming? ? 'cliente' : (Watch.by_team?(item) ? 'equipe' : 'assistente'), content: text } # rubocop:disable Style/NestedTernaryOperator
  end

  def describe(item)
    return unless item

    text = Watch.text_of(item)
    kinds = item.attachments.map { |file| file.file_type.to_s }
    kinds -= ['audio'] if text.present?
    [text, kinds.any? ? "[anexo: #{kinds.join(', ')}]" : nil].compact_blank.join(' ').presence
  end
end
