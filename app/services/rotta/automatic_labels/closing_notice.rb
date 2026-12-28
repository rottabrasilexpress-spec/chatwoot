require 'base64'

# Calls Caio on his own WhatsApp when a client wants to close, and only then
# (Kelvin, 26/12/2026). It replaces the notice the n8n used to send for every
# client marked as Caio Atenção.
#
# The label rules find the candidates; the AI reads the conversation and
# confirms, because "vou preferir não fechar agora" also has the word. The
# message goes straight to Uazapi, with a picture and two link buttons.
class Rotta::AutomaticLabels::ClosingNotice
  KEY = 'closing_notice'.freeze
  CANDIDATES = %w[quer_fechar quer_fechar_com_empecilho aceite contrato pagamento documento comprovante sem_contrato].freeze
  # The data for the contract is there: no AI has to confirm it.
  NO_CONTRACT = 'sem_contrato'.freeze
  # Without the AI only the clear words count.
  CLEAR = %w[quer_fechar aceite].freeze
  MIN_CONFIDENCE = 0.7
  # The client sends several messages in a row: one notice for all of them.
  EVERY = 24.hours
  DELAY = 20.seconds
  CONTEXT_MESSAGES = 10
  # Closed, being closed by somebody, or out of Caio's hands.
  STAGES_OUT = %w[clientes-fechados finalizados emitir-contrato kelvin arquivado arquivados].freeze
  DEFAULT_PHONE = '5511991262866'.freeze
  PICTURE = Rails.root.join('app/services/rotta/automatic_labels/quer_fechar.jpg').freeze
  TIMEOUT_SECONDS = 30
  LABEL_TITLES = {
    'primeiro-contato' => 'Primeiro contato', 'segundo-contato' => 'Segundo contato', 'terceiro-contato' => 'Terceiro contato',
    'ultimo-contato' => 'Último contato', 'contato-instantaneo' => 'Contato instantâneo', 'orcamento-feito' => 'Orçamento feito',
    'orcamento-tentativa-2' => 'Orçamento tentativa 2', 'orcamento-tentativa-3' => 'Orçamento tentativa 3',
    'orcamento-tentativa-4' => 'Orçamento tentativa 4', 'orcamento-5-dias' => 'Orçamento 5 dias',
    'orcamento-10-dias' => 'Orçamento 10 dias', 'orcamento-15-dias' => 'Orçamento 15 dias',
    'orcamento-instantaneo' => 'Orçamento instantâneo', 'mudanca-futura' => 'Mudança futura', 'caio-atencao' => 'Caio Atenção'
  }.freeze

  Rules = Rotta::AutomaticLabels::CaioRules
  Classifier = Rotta::AutomaticLabels::HumanNeedClassifier

  # The category that makes this message worth a look, or nil.
  def self.category_of(message)
    found = Rules.analyze(message.content).categories & CANDIDATES
    return found.first if found.any?

    'documento' if message.attachments.any? { |item| item.file_type.to_s == 'file' }
  end

  def self.schedule(message, category)
    return unless CANDIDATES.include?(category)

    Rotta::ClosingNoticeJob.set(wait: DELAY).perform_later(message.id, category)
  end

  # Shared with Rotta::CaioWaiting: the same phone, by the same way.
  def self.phone
    ENV.fetch('ROTTABRASIL_CAIO_WHATSAPP', DEFAULT_PHONE).gsub(/\D/, '')
  end

  def self.base_url
    ENV.fetch('ROTTABRASIL_UAZAPI_BASE_URL', 'https://transportadoras.uazapi.com').delete_suffix('/')
  end

  def self.headers
    token = ENV['ROTTABRASIL_UAZAPI_TOKEN'].presence || ENV['ROTTABRASIL_UAZAPI_INSTANCE_TOKEN'].presence
    { 'Accept' => 'application/json', 'Content-Type' => 'application/json', 'token' => token }
  end

  def self.chat_link(conversation)
    host = ENV.fetch('FRONTEND_URL', 'https://atendimento.via-cargo.com').delete_suffix('/')
    "#{host}/app/accounts/#{conversation.account_id}/conversations/#{conversation.display_id}"
  end

  delegate :phone, :base_url, :headers, to: :class, private: true

  def initialize(message, category, classifier: nil, http_client: HTTParty)
    @message = message
    @category = category
    @conversation = message.conversation
    @classifier = classifier || Classifier.new
    @http_client = http_client
  end

  def call
    return if out_of_reach? || noticed_recently?

    decision = wants_to_close
    return record('skipped', reason: decision[:reason]) unless decision[:yes]
    return unless reserve(decision[:reason])

    deliver
  end

  private

  # A client with KELVIN is out of reach until CaioDecision calls Caio for him.
  def out_of_reach?
    out = labels & STAGES_OUT
    out -= ['kelvin'] if labels.include?('caio-atencao')
    out.any?
  end

  def noticed_recently?
    logs.where(status: %w[sending applied unconfirmed]).exists?(['created_at > ?', EVERY.ago])
  end

  def logs
    RottaAutomaticLabelLog.where(conversation_id: @conversation.id, automation_key: KEY)
  end

  def wants_to_close
    return { yes: true, reason: 'Mandou os dados e está sem contrato' } if @category == NO_CONTRACT

    # With KELVIN on, "fechado" may only confirm the list of a recalculation.
    note = Rotta::AutomaticLabels::CaioDecision::KELVIN_NOTE if labels.include?('kelvin')
    decision = @classifier.closing_decision({ phase: 'post_quote', hint: note, last_message: written,
                                              recent_messages: recent_messages }.compact)
    { yes: decision.alert? && decision.confidence >= MIN_CONFIDENCE, reason: decision.reason }
  rescue Classifier::Error => e
    { yes: CLEAR.include?(@category), reason: "IA indisponível: #{e.message}".first(200) }
  end

  # What the client wrote since this message, read together.
  def written
    @written ||= begin
      later = @conversation.messages.where(message_type: :incoming, private: false).where('messages.id >= ?', @message.id)
                           .reorder(:id).limit(CONTEXT_MESSAGES)
      later.filter_map { |item| describe(item) }.join(' / ').first(Classifier::MAX_MESSAGE_CHARS)
    end
  end

  def recent_messages
    earlier = @conversation.messages.where(private: false, message_type: [:incoming, :outgoing]).where.not(status: :failed)
                           .where('messages.id < ?', @message.id).reorder(id: :desc).limit(CONTEXT_MESSAGES)
    earlier.to_a.reverse.filter_map do |item|
      text = describe(item)
      { role: item.message_type == 'incoming' ? 'cliente' : 'empresa', content: text } if text
    end
  end

  def describe(item)
    types = item.attachments.map { |attachment| attachment.file_type.to_s }
    [Rules.clean(item.content).squish.presence, types.any? ? "[anexo: #{types.join(', ')}]" : nil].compact.join(' ').presence
  end

  # Two messages arriving together must not call Caio twice.
  def reserve(reason)
    @conversation.with_lock do
      next false if noticed_recently?

      record('sending', reason: reason)
    end
  end

  def deliver
    response = post('/send/menu', menu)
    # Buttons are an extra: without them the same message goes as text.
    response = post('/send/text', { text: "#{text}\n\n#{links.map { |label, url| "#{label}: #{url}" }.join("\n")}" }) unless response.success?
    finish(response.success? ? 'applied' : 'failed', response.success? ? nil : "Uazapi HTTP #{response.code}")
  rescue Net::ReadTimeout, EOFError, Errno::ECONNRESET => e
    # It may have been delivered: sending again could call him twice.
    finish('unconfirmed', e.class.name)
  rescue StandardError => e
    finish('failed', e.class.name)
  end

  def post(path, body)
    @http_client.post("#{base_url}#{path}", headers: headers, timeout: TIMEOUT_SECONDS,
                                            body: body.merge(number: phone, track_source: 'chatwoot', track_id: "closing-#{@message.id}").to_json)
  end

  def menu
    { type: 'button', text: text, footerText: 'Rotta Brasil Express', choices: links.map { |label, url| "#{label}|#{url}" },
      file: picture, mimetype: 'image' }.compact
  end

  def picture
    Base64.strict_encode64(File.binread(PICTURE)) if File.exist?(PICTURE)
  end

  def links
    [['💬 Abrir no chat', self.class.chat_link(@conversation)], (digits.present? ? ['📲 Chamar no WhatsApp', "https://wa.me/#{digits}"] : nil)].compact
  end

  def text
    @text ||= [
      (no_contract? ? '🚨 *CAIO, CLIENTE SEM CONTRATO!* 🚨' : '🚨 *CAIO, CLIENTE QUER FECHAR!* 🚨'),
      (no_contract? ? 'Ele já mandou os dados e acha que a mudança está confirmada, mas *o contrato não foi feito*.' : nil),
      [fact('👤', 'Cliente', contact.name), fact('📱', 'WhatsApp', pretty_phone), fact('🏷️', label_names.many? ? 'Etiquetas' : 'Etiqueta', label_names.join(' e '))],
      [fact('📍', 'Rota', route), fact('🗓️', 'Coleta', profile['move_date']), fact('💰', 'Valor', profile['budget_value'])],
      (written.present? ? "💬 *Mensagem do cliente:*\n_“#{plain(written).first(280)}”_" : nil),
      (no_contract? ? '📄 *Fale com ele agora e faça o contrato.*' : '🤝 *Bora fechar mais uma! Chama agora, antes que esfrie.*')
    ].filter_map { |part| Array(part).compact.join("\n").presence }.join("\n\n")
  end

  def no_contract?
    @category == NO_CONTRACT
  end

  def fact(icon, name, value)
    clean = plain(value)
    "#{icon} *#{name}:* #{clean}" if clean.present?
  end

  # What the client wrote cannot break the bold and italic of the message.
  def plain(value)
    value.to_s.gsub(/[*_~`]/, '').squish
  end

  def route
    places = profile.values_at('origin', 'destination').map { |place| plain(place) }
    places.join(' → ') if places.all?(&:present?)
  end

  def profile
    @profile ||= contact.custom_attributes.to_h['rotta_move_profile'].to_h
  end

  def label_names
    @label_names ||= labels.map { |label| LABEL_TITLES[label] || label.tr('-', ' ').capitalize }.uniq
  end

  def labels
    @labels ||= @conversation.label_list.map do |label|
      I18n.transliterate(label.to_s).downcase.gsub(/[^a-z0-9]+/, '-').gsub(/^-|-$/, '').sub(/\A\d+-/, '')
    end
  end

  def contact
    @conversation.contact
  end

  def digits
    contact.phone_number.to_s.gsub(/\D/, '')
  end

  def pretty_phone
    national = digits.delete_prefix('55')
    national.sub(/\A(\d{2})(\d{4,5})(\d{4})\z/, '(\1) \2-\3')
  end

  # One line per message, in the same log as the other label automations.
  def record(status, reason: nil)
    @log = RottaAutomaticLabelLog.create!(
      account: @conversation.account, conversation: @conversation, message: @message, automation_key: KEY,
      event_key: "#{@message.id}:#{KEY}", status: status, metadata: { 'reason' => reason, 'category' => @category }.compact
    )
  rescue ActiveRecord::RecordNotUnique, ActiveRecord::RecordInvalid
    nil
  end

  def finish(status, error)
    @log.update!(status: status, error_message: error)
    Rails.logger.info("[RottaClosingNotice] conversation=#{@conversation.display_id} status=#{status}")
  end
end
