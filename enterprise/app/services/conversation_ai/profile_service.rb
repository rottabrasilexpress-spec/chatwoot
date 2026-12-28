require 'json'

class ConversationAi::ProfileService
  PROFILE_KEY = 'rotta_move_profile'.freeze
  MODEL = GlobalAiAssistant::ProviderConfig::MODEL
  FALLBACK_MODEL = GlobalAiAssistant::ProviderConfig::FALLBACK_MODEL
  PROFILE_FIELDS = %w[
    origin destination origin_address destination_address move_date collection_window budget_value items observations
    helpers_origin helpers_destination assembly_items disassembly_items
  ].freeze
  PROVIDER_TIMEOUT_SECONDS = 12
  # The contract reads the whole conversation with the AI every time: a longer
  # wait, because a wrong value or address costs more than a few seconds.
  THOROUGH_TIMEOUT_SECONDS = 120
  THOROUGH_MAX_TOKENS = 16_000
  THOROUGH_CONTEXT_CHARACTERS = 90_000
  # Newest model with deep reasoning for the contract; the fallback answers
  # when this one is unavailable. ROTTA_CONTRACT_AI_MODEL changes it.
  THOROUGH_MODEL = 'deepseek/deepseek-v4.1-flash-1214'.freeze
  AUDIT_FIELDS = %w[origin_address destination_address move_date collection_window budget_value items].freeze
  ROUTE_FIELDS = %w[origin destination].freeze
  # Full street addresses for the contract. origin/destination stay "Cidade/UF"
  # for the route shown on the list; these keep the latest complete address.
  ADDRESS_FIELDS = %w[origin_address destination_address].freeze
  # A street name plus a number, a CEP or a planned-area block: a city or a
  # neighbourhood alone is not an address the contract can use.
  STREET = /\b(rua|r\.|av\.?|avenida|travessa|tv\.?|alameda|al\.|estrada|est\.|rodovia|rod\.|pra[cç]a|largo|servid[aã]o|via|quadra|qd\.?|condom[ií]nio|ch[aá]cara|s[ií]tio|fazenda|linha)(\s|$)/i
  PLANNED_AREA = /\b((?-i:S[A-Z]{1,4}|Q[A-Z]{1,2}|CL[NS]|EQ[NS]{1,2})|bloco|bl\.|conjunto|conj\.|lote|apto\.?|apartamento)\s*\d/i
  CEP = /\b\d{5}-?\d{3}\b/
  ORIGIN_LABEL = /(?:endere[cç]o\s+(?:de\s+|da\s+|do\s+)?)?(?:origem|coleta|retirada|sa[ií]da)/i
  DESTINATION_LABEL = /(?:endere[cç]o\s+(?:de\s+|da\s+|do\s+)?)?(?:destino|entrega)/i
  INTEGER_FIELDS = %w[helpers_origin helpers_destination].freeze
  TEAM_FIELDS = %w[budget_value items].freeze
  CORE_PROFILE_FIELDS = %w[
    origin destination move_date budget_value items
    helpers_origin helpers_destination
  ].freeze
  EMPTY_VALUES = ['não informado', 'nao informado', 'não consta', 'nao consta', 'null', 'n/a'].freeze

  def self.full_address?(value)
    text = value.to_s.squish
    text.match?(CEP) || (text.match?(STREET) && text.match?(/\d/)) || text.match?(PLANNED_AREA)
  end

  # only_missing: never replaces a city route already in the profile; the full
  # addresses are always brought up to date with the latest one in the chat.
  # with_addresses: the AI is asked when the chat has no labelled address.
  # thorough: always asks the AI (for the contract), the fixed rules only fill
  # what the AI left out. Every AI value still needs a literal quote.
  def initialize(conversation:, user:, route_only: false, only_missing: false, with_addresses: false, thorough: false)
    @conversation = conversation
    @user = user
    @route_only = route_only
    @only_missing = only_missing
    @with_addresses = with_addresses || thorough
    @thorough = thorough
    @contact = conversation.contact
  end

  def call
    raise ArgumentError, 'O contato da conversa não está disponível.' if @contact.blank?

    context = if @thorough
                ConversationAi::ProfileContextBuilder.new(conversation: @conversation, character_limit: THOROUGH_CONTEXT_CHARACTERS,
                                                          recent_count: 40, include_transcripts: true).call
              else
                ConversationAi::ProfileContextBuilder.new(conversation: @conversation).call
              end
    messages = context[:messages]
    original_profile = existing_profile
    @move_id = current_move_id
    original_name = @contact.name
    deterministic = merge_deterministic_evidence({ 'profile' => {}, 'evidence' => {} }, messages)
    extracted, partial = extract_with_fallback(messages, deterministic, original_profile)
    audit = @thorough && !partial ? audit!(extracted, messages) : {}
    @kept_fields = []
    profile, changed_fields, name_changed = save_profile(extracted, messages, original_profile, original_name)
    enqueue_photo_links(profile)
    # Neither the quote nor the check is about the value the team typed.
    evidence = extracted['evidence'].is_a?(Hash) ? extracted['evidence'].except(*@kept_fields) : {}

    {
      ok: true,
      contact: { id: @contact.id, name: @contact.name },
      profile: profile,
      changed_fields: changed_fields,
      partial: partial,
      contact_name_changed: name_changed,
      kept_fields: @kept_fields,
      evidence: evidence,
      audit: audit.except(*@kept_fields),
      message_count: messages.length,
      context_metrics: context[:metrics]
    }
  ensure
    log_context_metrics(context[:metrics]) if context && context[:metrics]
  end

  private

  def extract_with_fallback(messages, deterministic, original_profile)
    return [deterministic, false] if messages.empty?
    return [deterministic, false] if !@thorough && deterministic_profile_complete?(deterministic, messages)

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

  # "Novo transporte" (RottaHub::NewMove) empties the profile: a reading that
  # began before it is about the other move.
  def current_move_id
    RottaHub::NewMove.current(@contact)&.dig('freight_id')
  end

  def save_profile(extracted, messages, original_profile, original_name)
    @contact.with_lock do
      next [existing_profile, [], false] if current_move_id != @move_id

      profile = existing_profile
      repaired = repair_stored!(profile)
      fields = @route_only ? ROUTE_FIELDS + ADDRESS_FIELDS : PROFILE_FIELDS
      changed_fields = fields.filter_map do |field|
        value = normalise_field(field, extracted.dig('profile', field))
        next if value.nil? || !valid_evidence?(field, extracted.dig('evidence', field), messages)
        next unless profile[field] == original_profile[field] || repaired.include?(field)
        next if @only_missing && profile[field].present? && !ADDRESS_FIELDS.include?(field)
        next if profile[field].to_s == value.to_s

        if typed_by_team?(field, profile, extracted.dig('evidence', field), messages)
          @kept_fields << field
          next
        end

        profile[field] = value
        field
      end
      changed_fields = (repaired + changed_fields).uniq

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
    model_call([
                 { role: 'system', content: system_prompt },
                 { role: 'user', content: JSON.generate({
                   current_contact_name: @contact.name,
                   current_profile: existing_profile,
                   current_time: Time.current.in_time_zone('America/Sao_Paulo').iso8601,
                   conversation_messages: messages,
                   retry_instruction: retry_request ? 'Responda novamente agora, somente com o objeto JSON obrigatório e sem texto adicional.' : nil
                 }) }
               ])
  end

  # thorough: deep reasoning on the newest model, the fallback if that one is
  # unavailable. Otherwise the quick reading, without reasoning.
  def model_call(messages)
    api_key = GlobalAiAssistant::ProviderConfig.api_key
    raise ArgumentError, 'A credencial DeepSeek/OpenRouter da IA global não está configurada.' if api_key.blank?
    return client(api_key, MODEL, PROVIDER_TIMEOUT_SECONDS, { enabled: false }, nil).call(messages) unless @thorough

    model = ENV['ROTTA_CONTRACT_AI_MODEL'].presence || THOROUGH_MODEL
    begin
      client(api_key, model, THOROUGH_TIMEOUT_SECONDS, { effort: 'high', exclude: true }, THOROUGH_MAX_TOKENS).call(messages)
    rescue RuntimeError => e
      raise unless model != FALLBACK_MODEL && e.message.match?(/HTTP (?:400|402|403|404|429|5\d\d)/)

      Rails.logger.warn("[ConversationAi::Profile] #{model} unavailable, fallback: #{e.message.first(80)}")
      client(api_key, FALLBACK_MODEL, THOROUGH_TIMEOUT_SECONDS, { effort: 'high', exclude: true }, THOROUGH_MAX_TOKENS).call(messages)
    end
  end

  def client(api_key, model, timeout, reasoning, max_tokens)
    options = { api_key: api_key, api_base: GlobalAiAssistant::ProviderConfig.api_base, timeout: timeout, reasoning: reasoning, model: model }
    options[:max_tokens] = max_tokens if max_tokens
    GlobalAiAssistant::OpenRouterClient.new(**options)
  end

  # Second reading, also with deep reasoning: checks each value the first one
  # brought against the whole conversation. A correction only counts with a
  # literal quote; a doubt marks the field for the agent to confirm.
  def audit!(extracted, messages)
    candidate = AUDIT_FIELDS.index_with { |field| extracted.dig('profile', field) }
    response = model_call([
                            { role: 'system', content: audit_prompt },
                            { role: 'user', content: JSON.generate({
                              current_time: Time.current.in_time_zone('America/Sao_Paulo').iso8601,
                              extracted: candidate,
                              evidence: extracted['evidence'].to_h.slice(*AUDIT_FIELDS),
                              conversation_messages: messages
                            }) }
                          ])
    fields = parse_response(response)['fields']
    return {} unless fields.is_a?(Hash)

    AUDIT_FIELDS.each_with_object({}) do |field, audit|
      verdict = fields[field]
      next unless verdict.is_a?(Hash)

      status = verdict['verdict'].to_s
      evidence = verdict['evidence']
      if status == 'corrected' && normalise_field(field, verdict['value']) && valid_evidence?(field, evidence, messages)
        extracted['profile'][field] = verdict['value']
        extracted['evidence'][field] = evidence
      elsif status == 'corrected'
        status = 'uncertain'
      end
      audit[field] = { 'verdict' => status, 'reason' => verdict['reason'].to_s.squish.first(220) }
    end
  rescue StandardError => e
    Rails.logger.warn("[ConversationAi::Profile] audit skipped: #{e.class}")
    {}
  end

  def audit_prompt
    <<~PROMPT
      Você é o auditor do contrato de mudança da Rotta Brasil Express. Recebe a conversa inteira e
      os dados que outra leitura extraiu. Pense com cuidado, mensagem por mensagem, do começo ao fim,
      e confira cada campo contra a conversa. A resposta deve ser SOMENTE um objeto JSON, sem markdown.

      Campos: origin_address e destination_address (endereço completo mais recente: logradouro,
      número, complemento, bairro, cidade/UF; o CEP é opcional: a falta dele nunca é dúvida e nunca
      aparece em reason); move_date (data de coleta combinada mais
      recente); collection_window (janela ou falta de flexibilidade da coleta); budget_value (valor
      do frete que vale agora: o último valor enviado pela equipe, na opção escolhida; a verdade
      é sempre a da equipe, e o cliente insistir num valor antigo ou citar uma mensagem antiga
      não muda o valor); items (última lista completa enviada pela equipe, com quantidades).

      Para cada campo responda um verdict:
      - "confirmed": o valor extraído é o mais recente e está certo;
      - "corrected": está errado ou desatualizado; traga o value certo e evidence com
        message_id e uma citação literal curta copiada da mensagem;
      - "uncertain": a conversa é ambígua (ex.: duas opções de valor sem escolha do cliente,
        endereço incompleto, data não confirmada); explique em reason.
      Em reason, escreva em português, curto, o motivo que o atendente precisa saber.
      Nunca invente: sem evidência literal, use "uncertain".

      Formato:
      {"fields": {"budget_value": {"verdict": "confirmed", "value": null, "evidence": null, "reason": "..."}}}
    PROMPT
  end

  def system_prompt
    <<~PROMPT
      Você é o extrator operacional do perfil de mudança da Rotta Brasil Express.
      Trabalhe somente com a conversa atual fornecida no JSON. Não use conhecimento externo,
      outra conversa ou suposição. A resposta deve ser SOMENTE um objeto JSON válido, sem markdown.

      Leia toda a cronologia. Quando houver versões conflitantes de um dado, use a declaração
      explícita mais recente do cliente ou da equipe. Não substitua um dado atual por vazio,
      "não informado" ou uma inferência. Se um campo não tiver evidência explícita, retorne null.
      origin e destination são só "Cidade/UF". origin_address e destination_address são o
      endereço completo mais recente que o cliente (ou a equipe, confirmando o cliente) informou:
      logradouro, número, complemento, bairro e cidade/UF, como aparecem na conversa, com o CEP só
      se ele foi informado: endereço sem CEP é completo. Se o
      cliente mudou o endereço depois, use o mais novo. Uma cidade, bairro ou "Cidade/UF" sozinho
      não é endereço completo: nesse caso retorne null.
      budget_value é o valor do frete que vale agora, e a verdade é sempre a da equipe: é o
      último valor enviado pela equipe (orçamento, recálculo ou valor confirmado pela equipe),
      citado de uma mensagem da equipe. Se houver opções (com e sem ajudante, com e sem
      montagem), use a que o cliente escolheu; se ele não escolheu, use a do último orçamento.
      O cliente pedir ou insistir num valor antigo não muda o valor. Citações de mensagens
      antigas dentro da resposta do cliente ("> ..." ou "Reply:") não são valores novos.
      Valores de desconto recusados ou orçamentos anteriores a um recálculo não valem.
      move_date é a data de coleta combinada mais recente. collection_window descreve a
      flexibilidade da coleta como foi combinada: a janela (ex.: "coleta entre 27 e 31/12") ou
      "sem flexibilidade, só no dia 29/12" quando o cliente disse que só pode naquele dia.
      items é a lista completa e atual, com quantidades, depois de todas as inclusões e retiradas,
      um item por linha no formato "• [quantidade] item" (ex.: "• [2] Cadeiras"). Vale a última
      lista enviada pela equipe; cite uma mensagem da equipe.
      disassembly_items são os móveis que a equipe vai desmontar na origem e assembly_items os
      móveis que vai montar no destino, inclusive os que o cliente disse que já vêm desmontados,
      em caixa ou em módulos e só precisam ser montados. Um móvel por linha, no formato
      "• Torre quente (cozinha)" ou "• [2] Armário aéreo" quando houver mais de um igual; nunca
      escreva só "móveis", "itens" ou "montagem". Parta da última lista enviada pela equipe
      (linhas "MONTAGEM:" e "DESMONTAGEM:" do orçamento) e acrescente cada móvel que o cliente
      pediu para montar ou desmontar depois desse orçamento, com " (pedido, ainda não orçado)" no
      fim da linha. Se o cliente pediu montagem ou desmontagem sem dizer quais móveis, escreva uma
      linha "A DEFINIR: " seguida da frase dele. Se ele disse que não precisa, escreva "Não precisa".
      observations são os avisos operacionais, um por linha, cada linha começando por uma destas
      categorias e dois-pontos: "Pagamento:", "Acesso:", "Ajudantes:", "Itens especiais:",
      "Datas:", "Contato:", "Referência:" ou "Outros:" (ex.: "Pagamento: 20% de sinal, 40% na
      carga, 40% na entrega"; "Acesso: prédio sem elevador, 3º andar"). Frases curtas, sem repetir
      origem, destino, valor, lista de itens nem montagem, que já têm campo próprio.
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
          "origin_address": string|null,
          "destination_address": string|null,
          "move_date": string|null,
          "collection_window": string|null,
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
        match = matcher.call(message[:content].to_s, message)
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
        return unless ROUTE_FIELDS.include?(field) || ADDRESS_FIELDS.include?(field)

        current_index = messages.index { |item| item[:id].to_s == current_evidence['message_id'].to_s }
        return if current_index > messages.index(message)
      end

      result['profile'][field] = value
      result['evidence'][field] = { 'message_id' => message[:id], 'quote' => quote }
    end

    if (found = latest_message_with.call do |content, message|
      team_message?(message) && content.match(/R\$[\s\u00a0]*[\d.]+,\d{2}/)
    end)
      message, match = found
      quote = message[:content].to_s.lines.find { |line| line.include?(match[0]) }&.strip || match[0]
      fill_profile.call('budget_value', match[0], message, quote)
    end

    if (found = latest_message_with.call do |content, message|
      next nil unless team_message?(message)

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

    { 'origin_address' => ORIGIN_LABEL, 'destination_address' => DESTINATION_LABEL }.each do |field, label|
      next unless (found = latest_message_with.call { |content| labelled_address(content, label) })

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
    # "COLETA: Data:* A definir": a repeated label is formatting, not the value.
    value = value.sub(/\A(?:(?:data|coleta|origem|destino)\s*\*{0,3}\s*:\s*\*{0,3}\s*)+/i, '').strip
    return if value.blank? || value.match?(/\A(?:a definir|pendente|a confirmar|\[?\d+\]?|[-–—]+)\z/i)

    value = clean_route(value) if ROUTE_FIELDS.include?(field)
    # 18/12 (Nayane): "Torre, Armário da pia" vira um móvel por linha.
    if %w[assembly_items disassembly_items].include?(field) && !value.include?("\n")
      value = value.split(/\s*,\s*(?![^()]*\))/).map(&:strip).reject(&:blank?).map { |item| "• #{item}" }.join("\n")
    end

    { value: value, quote: match[0].strip }
  end

  # "BR-376, Apucarana - PR, Brasil" -> "Apucarana - PR": the route is a city,
  # never a highway or the country.
  def clean_route(value)
    route = value.sub(/,?\s*Brasil\z/i, '').sub(/\A(?:(?:BR|[A-Z]{2})-\d{2,3}(?:\s*km\s*\d+)?\s*,\s*)+/i, '').strip
    return route unless route.match?(/[\d,(]/)

    # A street address in the route field: keep only "Cidade - UF".
    city = route.scan(/([\p{L}][\p{L} '.’]*?)\s*[-\/]\s*([A-Z]{2})(?!\p{L})/).last ||
           route.scan(/(?:\A|,)\s*([^,\d]+?)\s*,\s*([A-Z]{2})\s*(?=,|\z)/).last
    city ? "#{city[0].strip} - #{city[1]}" : route
  end

  # "Origem: Avenida Blumenau, 891, Rota do Sol, Sorriso/MT", "Anotei a origem: ...",
  # "Endereço de destino: ...". The quote summaries ("Origem: Sorriso/MT") are
  # not full addresses and never match.
  def labelled_address(content, label)
    content.to_s.each_line do |line|
      plain = line.gsub(/[*_~]/, ' ').squish
      match = plain.match(/(?:\A|[\s(\d.)-])#{label.source}\s*:\s*(.+)\z/i)
      next unless match

      value = match[1].split(/\.\s+(?=(?:Agora|Me |E |Só |Pode|Qualquer|Assim|Vou|Segue|Obrigad))/).first.to_s
      value = value.sub(/[\s.,;]+\z/, '').squish
      next unless self.class.full_address?(value)

      quote = line.strip
      return { value: value.truncate(300), quote: quote } if quote.present?
    end
    nil
  end

  def deterministic_profile_complete?(extracted, messages)
    return false if client_wrote_after_summary?(extracted, messages)

    profile = extracted['profile'] || {}
    fields = @route_only ? ROUTE_FIELDS : CORE_PROFILE_FIELDS
    fields += ADDRESS_FIELDS if @with_addresses
    fields.all? do |field|
      normalise_field(field, profile[field]).present? && valid_evidence?(field, extracted['evidence'][field], messages)
    end
  end

  # A field typed in the profile stays until a newer message brings another
  # value. A field the team left blank is only filled again when a person asks
  # for it ("Preencher com IA" or the contract), never by the automatic reading.
  def typed_by_team?(field, profile, evidence, messages)
    @typed_times ||= Rotta::TypedProfile.times(@contact.custom_attributes)
    typed_at = @typed_times[field]
    return false if typed_at.nil? || (profile[field].blank? && @user.present?)

    message = messages.find { |item| item[:id].to_s == evidence.to_h['message_id'].to_s }
    Rotta::TypedProfile.holds?(typed_at, message&.dig(:created_at))
  end

  # Values saved by the older fixed rules: "Data:* A definir" is no date, and a
  # route is "Cidade - UF", not "BR-376, Apucarana - PR, Brasil".
  def repair_stored!(profile)
    repaired = []
    date = profile['move_date'].to_s
    if date.match?(/\A(?:data|coleta)\s*\*{0,3}\s*:/i)
      cleaned = date.sub(/\A(?:(?:data|coleta)\s*\*{0,3}\s*:\s*\*{0,3}\s*)+/i, '').strip
      cleaned = nil if cleaned.blank? || cleaned.match?(/\A(?:a definir|pendente|a confirmar)\z/i)
      cleaned.nil? ? profile.delete('move_date') : profile['move_date'] = cleaned
      repaired << 'move_date'
    end
    ROUTE_FIELDS.each do |field|
      next if profile[field].blank?

      cleaned = clean_route(profile[field].to_s)
      next if cleaned == profile[field] || cleaned.blank?

      profile[field] = cleaned
      repaired << field
    end
    repaired
  end

  # A client who wrote after the structured summary may have corrected the city
  # or the date ("a cidade é Califórnia-PR"): the AI reads the whole chat then.
  def client_wrote_after_summary?(extracted, messages)
    ids = %w[origin destination move_date].filter_map { |field| extracted.dig('evidence', field, 'message_id').to_s.presence }
    return false if ids.empty?

    last_index = ids.filter_map { |id| messages.index { |message| message[:id].to_s == id } }.max
    return false if last_index.nil?

    messages[(last_index + 1)..].to_a.any? { |message| message[:sender] == 'cliente' }
  end

  # Fotos do chat ligadas a cada movel da montagem (em segundo plano, sem atrasar o perfil).
  def enqueue_photo_links(profile)
    return if @route_only || (profile['assembly_items'].blank? && profile['disassembly_items'].blank?)

    Rotta::AssemblyPhotoLinkJob.perform_later(@conversation.id)
  rescue StandardError => e
    Rails.logger.warn("[ConversationAi::Profile] fotos da montagem: #{e.class}")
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

    text = clean_route(text) if ROUTE_FIELDS.include?(field)
    text = clean_furniture(text) if %w[assembly_items disassembly_items].include?(field)
    return nil if text.blank?

    text.truncate(8000)
  end

  # 18/12: "✅ SIM → guarda-roupa, cama" (Isabela's summary) becomes one piece per line.
  def clean_furniture(text)
    lines = text.split(/\n/).flat_map do |line|
      line = line.sub(/\A[\s•*\-]*/, '').sub(/\A(?:✅\s*)?sim\s*(?:→|->|:|-)\s*/i, '').strip
      line.include?(',') && !line.match?(/\(.*,.*\)/) && !line.match?(/\Aa definir/i) ? line.split(/\s*,\s*/) : [line]
    end
    lines.map(&:strip).reject(&:blank?).map { |line| "• #{line}" }.join("\n")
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
    return false if TEAM_FIELDS.include?(field) && !team_message?(message)

    collapsed_quote = collapse_text(quote)
    collapsed_content = collapse_text(message[:content])
    collapsed_content.include?(collapsed_quote)
  end

  # Value and item list are what the team sent: a client asking for an old value,
  # or quoting an old message, never sets them.
  def team_message?(message)
    sender = message[:sender].to_s
    sender.present? && sender != 'cliente' && !sender.start_with?('nota privada')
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
