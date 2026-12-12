require 'json'

class ConversationAi::ProfileService
  PROFILE_KEY = 'rotta_move_profile'.freeze
  MODEL = GlobalAiAssistant::ProviderConfig::MODEL
  PROFILE_FIELDS = %w[
    origin destination move_date budget_value items observations
    helpers_origin helpers_destination assembly_items disassembly_items
  ].freeze
  PROVIDER_TIMEOUT_SECONDS = 12
  ROUTE_FIELDS = %w[origin destination].freeze
  INTEGER_FIELDS = %w[helpers_origin helpers_destination].freeze
  CORE_PROFILE_FIELDS = %w[
    origin destination move_date budget_value items
    helpers_origin helpers_destination
  ].freeze
  EMPTY_VALUES = ['não informado', 'nao informado', 'não consta', 'nao consta', 'null', 'n/a'].freeze

  # only_missing: never replaces a value already in the profile.
  def initialize(conversation:, user:, route_only: false, only_missing: false)
    @conversation = conversation
    @user = user
    @route_only = route_only
    @only_missing = only_missing
    @contact = conversation.contact
  end

  def call
    raise ArgumentError, 'O contato da conversa não está disponível.' if @contact.blank?

    context = ConversationAi::ProfileContextBuilder.new(conversation: @conversation).call
    messages = context[:messages]
    original_profile = existing_profile
    original_name = @contact.name
    deterministic = merge_deterministic_evidence({ 'profile' => {}, 'evidence' => {} }, messages)
    extracted, partial = extract_with_fallback(messages, deterministic, original_profile)
    profile, changed_fields, name_changed = save_profile(extracted, messages, original_profile, original_name)

    {
      ok: true,
      contact: { id: @contact.id, name: @contact.name },
      profile: profile,
      changed_fields: changed_fields,
      partial: partial,
      contact_name_changed: name_changed,
      evidence: extracted['evidence'].is_a?(Hash) ? extracted['evidence'] : {},
      message_count: messages.length,
      context_metrics: context[:metrics]
    }
  ensure
    log_context_metrics(context[:metrics]) if context && context[:metrics]
  end

  private

  def extract_with_fallback(messages, deterministic, original_profile)
    return [deterministic, false] if deterministic_profile_complete?(deterministic, messages) || messages.empty?

    model_result = extract_profile(messages)
    [merge_deterministic_evidence(model_result, messages), false]
  rescue GlobalAiAssistant::OpenRouterClient::TimeoutError, RuntimeError, ArgumentError => e
    usable = deterministic['profile'].any? do |field, value|
      normalise_field(field, value) && valid_evidence?(field, deterministic['evidence'][field], messages)
    end
    raise unless usable || original_profile.present?

    status = e.message.to_s[/\bHTTP (\d{3})\b/, 1]
    Rails.logger.warn("[ConversationAi::Profile] fallback account_id=#{@conversation.account_id} " \
                      "conversation_id=#{@conversation.display_id} error=#{e.class} provider_status=#{status || '-'}")
    [deterministic, true]
  end

  def save_profile(extracted, messages, original_profile, original_name)
    @contact.with_lock do
      profile = existing_profile
      fields = @route_only ? ROUTE_FIELDS : PROFILE_FIELDS
      changed_fields = fields.filter_map do |field|
        value = normalise_field(field, extracted.dig('profile', field))
        next if value.nil? || !valid_evidence?(field, extracted.dig('evidence', field), messages)
        next unless profile[field] == original_profile[field]
        next if @only_missing && profile[field].present?
        next if profile[field].to_s == value.to_s

        profile[field] = value
        field
      end

      contact_name = normalise_name(extracted['contact_name'])
      current_base_name = @contact.name.to_s.sub(RottaPickup::LEGACY_SUFFIX, '').strip
      name_changed = !@route_only && @contact.name == original_name && contact_name.present? && contact_name != current_base_name &&
                     valid_evidence?('contact_name', extracted.dig('evidence', 'contact_name'), messages)

      if changed_fields.present? || name_changed
        @contact.update!(name: name_changed ? contact_name : @contact.name,
                         custom_attributes: (@contact.custom_attributes || {}).merge(PROFILE_KEY => profile))
        record_audit!(profile, changed_fields, contact_name, name_changed)
      end
      [profile, changed_fields, name_changed]
    end
  end

  def extract_profile(messages)
    attempts = 0

    begin
      attempts += 1
      parse_response(ask_model(messages, retry_request: attempts > 1))
    rescue ArgumentError => e
      raise unless attempts < 2 && e.message.match?(/JSON|formato de perfil/i)

      retry
    end
  end

  def ask_model(messages, retry_request: false)
    api_key = GlobalAiAssistant::ProviderConfig.api_key
    raise ArgumentError, 'A credencial DeepSeek/OpenRouter da IA global não está configurada.' if api_key.blank?

    GlobalAiAssistant::OpenRouterClient.new(
      api_key: api_key,
      api_base: GlobalAiAssistant::ProviderConfig.api_base,
      timeout: PROVIDER_TIMEOUT_SECONDS,
      reasoning: { enabled: false }
    ).call([
      { role: 'system', content: system_prompt },
      { role: 'user', content: JSON.generate({
        current_contact_name: @contact.name,
        current_profile: existing_profile,
        conversation_messages: messages,
        retry_instruction: retry_request ? 'Responda novamente agora, somente com o objeto JSON obrigatório e sem texto adicional.' : nil
      }) }
    ])
  end

  def system_prompt
    <<~PROMPT
      Você é o extrator operacional do perfil de mudança da Rotta Brasil Express.
      Trabalhe somente com a conversa atual fornecida no JSON. Não use conhecimento externo,
      outra conversa ou suposição. A resposta deve ser SOMENTE um objeto JSON válido, sem markdown.

      Leia toda a cronologia. Quando houver versões conflitantes de um dado, use a declaração
      explícita mais recente do cliente ou da equipe. Não substitua um dado atual por vazio,
      "não informado" ou uma inferência. Se um campo não tiver evidência explícita, retorne null.
      Para cada campo não nulo, informe em evidence uma mensagem existente e uma citação literal
      curta dessa mensagem. A citação precisa ser copiável do conteúdo da mensagem.
      O nome só pode ser alterado quando o nome real estiver explicitamente informado na conversa.
      Inclua notas privadas no raciocínio, mas não invente informação a partir delas.

      Antes de responder, faça uma auditoria campo a campo em todas as mensagens. Procure
      explicitamente por: origem e destino; data ou janela de mudança; cada valor em reais;
      inventário completo com quantidades; ajudantes na origem e no destino; montagem;
      desmontagem; e observações operacionais. Mensagens da equipe com orçamento, resumo ou
      inventário estruturado também são evidências textuais válidas. Se o cliente disser que
      não precisa de ajudantes, montagem ou desmontagem, isso é uma declaração explícita e
      pode ser representado por zero ou por "não precisa", conforme o campo. Nunca retorne
      null para um campo apenas porque a informação está em uma mensagem longa: extraia a
      frase literal e registre-a em evidence. Faça uma última varredura antes de responder.

      O JSON obrigatório tem este formato:
      {
        "contact_name": string|null,
        "profile": {
          "origin": string|null,
          "destination": string|null,
          "move_date": string|null,
          "budget_value": string|null,
          "items": string|null,
          "observations": string|null,
          "helpers_origin": integer|null,
          "helpers_destination": integer|null,
          "assembly_items": string|null,
          "disassembly_items": string|null
        },
        "evidence": {
          "contact_name": {"message_id": integer, "quote": string},
          "origin": {"message_id": integer, "quote": string}
        }
      }

      Repita em evidence apenas os campos realmente preenchidos. Não preencha com zero quando
      a quantidade de ajudantes não estiver explícita. Preserve acentos e valores exatamente como
      aparecem na conversa. O campo items pode ser uma lista compacta, mas deve ser suportado por
      uma ou mais citações textuais existentes.
    PROMPT
  end

  def parse_response(content)
    raw = content.to_s.strip
    raw = raw.gsub(/\A```(?:json)?\s*/i, '').gsub(/\s*```\z/, '')
    parsed = JSON.parse(raw)
    raise ArgumentError, 'A IA retornou um formato de perfil inválido.' unless parsed.is_a?(Hash)

    %w[profile evidence].each do |key|
      parsed[key] = {} unless parsed[key].is_a?(Hash)
    end
    parsed
  rescue JSON::ParserError
    raise ArgumentError, 'A IA não retornou o perfil em JSON válido.'
  end

  # Structured quote messages are deliberately used as a narrow safety net. The model
  # remains the source of interpretation, while these explicit markers prevent a long
  # operational summary from dropping fields such as the inventory or quoted amount.
  def merge_deterministic_evidence(extracted, messages)
    result = extracted.is_a?(Hash) ? extracted.deep_stringify_keys : {}
    result['profile'] = result['profile'].is_a?(Hash) ? result['profile'] : {}
    result['evidence'] = result['evidence'].is_a?(Hash) ? result['evidence'] : {}

    latest_message_with = lambda do |&matcher|
      messages.reverse_each do |message|
        match = matcher.call(message[:content].to_s)
        return [message, match] if match
      end
      nil
    end

    fill_profile = lambda do |field, value, message, quote|
      return unless normalise_field(field, value)
      current_evidence = result['evidence'][field]
      current_valid = normalise_field(field, result['profile'][field]) &&
                      valid_evidence?(field, current_evidence, messages)
      if current_valid
        return unless ROUTE_FIELDS.include?(field)

        current_index = messages.index { |item| item[:id].to_s == current_evidence['message_id'].to_s }
        return if current_index > messages.index(message)
      end

      result['profile'][field] = value
      result['evidence'][field] = { 'message_id' => message[:id], 'quote' => quote }
    end

    if (found = latest_message_with.call { |content| content.match(/R\$[\s\u00a0]*[\d.]+,\d{2}/) })
      message, match = found
      quote = message[:content].to_s.lines.find { |line| line.include?(match[0]) }&.strip || match[0]
      fill_profile.call('budget_value', match[0], message, quote)
    end

    if (found = latest_message_with.call do |content|
      item_pattern = /^\s*(?:[•*-]\s*)?\[\s*0*(\d+)\s*\]\s*(.+?)\s*$/
      entries = content.lines.filter_map do |line|
        line.match(item_pattern)
      end
      entries.length >= 2 ? entries : nil
    end)
      message, entries = found
      # Keep the evidence quote as an exact contiguous line from the source.
      # Joining separated inventory lines can make validation reject an otherwise
      # safe deterministic result when structured summary lines sit between them.
      quote = entries.first[0].strip
      items = entries.map { |entry| "• [#{entry[1].to_i}] #{entry[2].strip}" }.join("\n")
      fill_profile.call('items', items, message, quote)
    end

    if (found = latest_message_with.call { |content| content.match(/não precisa de ajudante|nao precisa de ajudante/i) })
      message, = found
      fill_profile.call('helpers_origin', 0, message, message[:content])
      fill_profile.call('helpers_destination', 0, message, message[:content])
      fill_profile.call('observations', message[:content].to_s.strip, message, message[:content])
    end

    if (found = latest_message_with.call do |content|
      content.match(/AJUDANTES:.*?ORIGEM:\s*\[\s*(\d+)\s*\].*?DESTINO:\s*\[\s*(\d+)\s*\]/i)
    end)
      message, match = found
      quote = match[0].strip
      fill_profile.call('helpers_origin', match[1].to_i, message, quote)
      fill_profile.call('helpers_destination', match[2].to_i, message, quote)
    end

    %w[origin destination move_date assembly_items disassembly_items].each do |field|
      next unless (found = latest_message_with.call { |content| structured_field_match(field, content) })

      message, match = found
      fill_profile.call(field, match[:value], message, match[:quote])
    end

    if (found = latest_message_with.call { |content| content.match(/Carga \(origem\):\s*Por conta do cliente/i) })
      message, = found
      fill_profile.call('helpers_origin', 0, message, message[:content].to_s.lines.find { |line| line.match?(/Carga \(origem\):\s*Por conta do cliente/i) }&.strip || message[:content])
    end

    if (found = latest_message_with.call { |content| content.match(/Descarga \(destino\):\s*Por conta do cliente/i) })
      message, = found
      fill_profile.call('helpers_destination', 0, message, message[:content].to_s.lines.find { |line| line.match?(/Descarga \(destino\):\s*Por conta do cliente/i) }&.strip || message[:content])
    end

    result
  end

  def structured_field_match(field, content)
    patterns = {
      'origin' => /(?:^|\n)[ \t]*(?:📍[ \t]*)?\*{0,3}[ \t]*(?:ENDERE[CÇ]O D[EAO][ \t]+)?ORIGEM(?:[ \t]*\([^)\r\n]+\))?[ \t]*\*{0,3}[ \t]*:[ \t]*\*{0,3}[ \t]*([^\r\n]+?)[ \t]*\*{0,3}[ \t]*\r?$/i,
      'destination' => /(?:^|\n)[ \t]*(?:📍[ \t]*)?\*{0,3}[ \t]*(?:ENDERE[CÇ]O D[EAO][ \t]+)?DESTINO(?:[ \t]*\([^)\r\n]+\))?[ \t]*\*{0,3}[ \t]*:[ \t]*\*{0,3}[ \t]*([^\r\n]+?)[ \t]*\*{0,3}[ \t]*\r?$/i,
      'move_date' => /(?:^|\n)\s*\*{0,3}\s*(?:🗓️\s*)?\*{0,3}\s*(?:COLETA|DATA)(?:\s*\*{0,3}\s*:\s*|\s*:\s*)(.+?)\*{0,3}\s*$/i,
      'assembly_items' => /(?:^|\n)\s*\*{0,3}\s*(?:🪛\s*)?\*{0,3}\s*MONTAGEM(?:\s*\*{0,3}\s*:\s*|\s*:\s*)(.+?)\*{0,3}\s*$/i,
      'disassembly_items' => /(?:^|\n)\s*\*{0,3}\s*(?:🪛\s*)?\*{0,3}\s*DESMONTAGEM(?:\s*\*{0,3}\s*:\s*|\s*:\s*)(.+?)\*{0,3}\s*$/i
    }
    match = content.match(patterns[field])
    return unless match

    value = match[1].strip.sub(/\A\*+\s*/, '').sub(/\s*\*+\z/, '')
    return if ROUTE_FIELDS.include?(field) && value.match?(/\A(?:a definir|pendente|a confirmar|\[?\d+\]?|[-–—]+)\z/i)

    { value: value, quote: match[0].strip }
  end

  def deterministic_profile_complete?(extracted, messages)
    profile = extracted['profile'] || {}
    fields = @route_only ? ROUTE_FIELDS : CORE_PROFILE_FIELDS
    fields.all? do |field|
      normalise_field(field, profile[field]).present? && valid_evidence?(field, extracted['evidence'][field], messages)
    end
  end

  def existing_profile
    attributes = @contact.custom_attributes || {}
    stored = attributes[PROFILE_KEY] || attributes['rottaMoveProfile'] || {}
    stored.is_a?(Hash) ? stored.deep_stringify_keys : {}
  end

  def normalise_field(field, value)
    return nil if value.nil?

    if INTEGER_FIELDS.include?(field)
      number = value.is_a?(Numeric) ? value.to_i : (Integer(value.to_s, 10) rescue nil)
      return nil if number.nil? || number.negative? || number > 99

      return number
    end

    text = value.to_s.strip
    return nil if text.blank? || EMPTY_VALUES.include?(text.downcase)

    text.truncate(8000)
  end

  def normalise_name(value)
    text = value.to_s.strip
    return nil if text.blank? || EMPTY_VALUES.include?(text.downcase) || text.length > 120

    text
  end

  def valid_evidence?(field, evidence, messages)
    return false unless evidence.is_a?(Hash)

    message = messages.find { |item| item[:id].to_s == evidence['message_id'].to_s }
    quote = evidence['quote'].to_s.strip
    return false if message.blank? || quote.blank?

    collapsed_quote = collapse_text(quote)
    collapsed_content = collapse_text(message[:content])
    collapsed_content.include?(collapsed_quote)
  end

  def collapse_text(value)
    I18n.transliterate(value.to_s).downcase.gsub(/\s+/, ' ').strip
  end

  def record_audit!(profile, changed_fields, contact_name, name_changed)
    return unless defined?(Enterprise::AuditLog)

    Enterprise::AuditLog.create!(
      action: 'conversation_ai_profile',
      auditable: @conversation,
      associated: @conversation.account,
      user: @user,
      username: @user&.email,
      audited_changes: {
        source: 'conversation_ai_profile',
        conversation_display_id: @conversation.display_id,
        contact_id: @contact.id,
        changed_fields: changed_fields,
        contact_name_changed: name_changed,
        contact_name: contact_name,
        profile: profile
      }.deep_stringify_keys
    )
  end

  def log_context_metrics(metrics)
    Rails.logger.info(
      "[ConversationAi::Profile] account_id=#{@conversation.account_id} " \
      "conversation_id=#{@conversation.display_id} messages=#{metrics[:message_count]} " \
      "selected=#{metrics[:selected_message_count]} chars=#{metrics[:selected_characters]} " \
      "truncated=#{metrics[:truncated]}"
    )
  end
end
