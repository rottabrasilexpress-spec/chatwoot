# "Precisa de uma pessoa": the notice on the conversation of a client in Caio
# Atenção whose reason nobody answered yet. It is not the label: the label
# stays, the notice leaves once a person of the team settles the reason.
#
# Everything lives in additional_attributes['rotta_caio_attention'], next to why
# the label was applied: `answered` (who settled it), `asked` (the team message
# the AI was not sure about, so the screen asks) and `not_yet` (the message
# somebody said does not settle it, for the whole team).
class Rotta::PersonNeeded
  LABEL = 'caio-atencao'.freeze
  KEY = 'rotta_caio_attention'.freeze
  # The label leaves and returns when the labels are rewritten: same reason.
  RETURN_WINDOW = 10.minutes
  CHECK_DELAY = 20.seconds
  MIN_CONFIDENCE = 0.6
  # Without the AI for this long, a real answer of the team is enough.
  WITHOUT_AI = 30.minutes
  REPLIES = 6
  CONTEXT_MESSAGES = 10
  SHORT_TEXT = 90
  # "Oi, bom dia! Só um momento, já verifico": nothing was answered yet.
  HOLD = /\A(?:(?:oi+|ola|opa|bom\ dia|boa\ (?:tarde|noite)|tudo\ bem|ok|certo|entendi|perfeito|combinado|obrigad[oa]|por\ favor|
              (?:so\ |me\ da\ |so\ me\ da\ )?(?:um|1)\ (?:momento|momentinho|minuto|minutinho|instante|segundo)(?:\ por\ favor)?|
              aguarde|aguarda|(?:ja|vou)\ (?:te\ |lhe\ )?(?:respondo|retorno|verifico|verificar|conferir|ver|confirmar|falo|chamo|retornar)
              (?:\ (?:aqui|isso|certinho|pra\ voce|para\ voce|ja|agora))*)\W*)+\z/x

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

    def hold?(text)
      plain = I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9]+/, ' ').strip
      plain.empty? || (plain.length <= SHORT_TEXT && plain.match?(HOLD))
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
    change! { reason }
  end

  # The newest thing the team wrote since the reason, or nil.
  def reply
    replies.last
  end

  # Reads what the team answered and closes the notice, or leaves the question
  # on the screen. Returns what it did.
  def check
    message = reply if pending?
    return :nothing unless message
    return :already_asked if info['asked'].to_i >= message.id

    decision = classifier.answered_decision(context)
    return answer!(message, 'ia', decision.reason) if decision.settled && decision.confidence >= MIN_CONFIDENCE

    ask!(message)
  rescue Classifier::Error => e
    Rails.logger.warn("[Rotta::PersonNeeded] conversation=#{@conversation.id} #{e.message.first(160)}")
    message.created_at < WITHOUT_AI.ago ? answer!(message, 'sem_ia', nil) : :later
  end

  # Somebody clicked "Já resolvi" or "Sim, resolvido". It holds even while the AI
  # still reads the last message: answer! gives up once somebody settled it.
  def resolve!(user)
    change! do |current|
      current.merge('answered' => { 'at' => now, 'by' => user.name, 'by_id' => user.id, 'how' => 'pessoa' })
    end
  end

  # "Desfazer" right after the click. Only what a person closed comes back.
  def reopen!
    change! { |current| current.dig('answered', 'how') == 'pessoa' ? current.except('answered') : current }
  end

  # "Ainda não": this message does not settle it, and nobody is asked again.
  def not_yet!(message_id)
    change! { |current| current.merge('not_yet' => message_id.to_i, 'asked' => [current['asked'].to_i, message_id.to_i].max) }
  end

  private

  def classifier
    @classifier ||= Classifier.new
  end

  def now
    Time.current.iso8601
  end

  def answer!(message, how, why)
    person = message.sender&.name if message.content_attributes.to_h['uazapi_track_source'] == 'chatwoot-human'
    done = change!(only: info['applied_at']) do |current|
      current.merge('answered' => { 'at' => now, 'by' => person, 'message_id' => message.id, 'how' => how,
                                    'why' => why.to_s.first(160).presence }.compact)
    end
    done ? :answered : :nothing
  end

  def ask!(message)
    change!(only: info['applied_at']) { |current| current.merge('asked' => message.id) } ? :asked : :nothing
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

  # The labels stay the same, so the conversation does not tell the screens.
  def broadcast
    account = @conversation.account
    tokens = account.account_users.includes(:user).filter_map do |membership|
      user = membership.user
      user.pubsub_token if ConversationPolicy.new({ user: user, account: account, account_user: membership }, @conversation).show?
    end
    # Inside somebody else's transaction the screens would read the old reason.
    job = Conversation.connection.open_transactions.zero? ? ActionCableBroadcastJob : ActionCableBroadcastJob.set(wait: 1.second)
    job.perform_later(tokens, Events::Types::CONVERSATION_UPDATED,
                                          { account_id: account.id, id: @conversation.display_id })
  end

  def replies
    @replies ||= begin
      rows = public_messages.where(message_type: :outgoing).where('messages.id > ?', info['message_id'].to_i)
      rows = rows.where('messages.created_at > ?', since) if since
      rows.reorder(id: :desc).limit(30).to_a.reverse.select { |item| Watch.by_team?(item) && !hold?(item) }.last(REPLIES)
    end
  end

  def hold?(message)
    message.attachments.empty? && self.class.hold?(Watch.answer_of(message.content.to_s))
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

  def context
    {
      reason: [info['reason'].presence || 'A equipe marcou este cliente para uma pessoa responder.', info['detail']].compact_blank.join(' '),
      asked: info['excerpt'],
      replies: replies.filter_map { |item| describe(item) },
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
    text = Watch.text_of(item)
    kinds = item.attachments.map { |file| file.file_type.to_s }
    kinds -= ['audio'] if text.present?
    [text, kinds.any? ? "[anexo: #{kinds.join(', ')}]" : nil].compact_blank.join(' ').presence
  end
end
