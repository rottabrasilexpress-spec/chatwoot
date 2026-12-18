require 'json'

# 18/12 (Kelvin): antes de uma mensagem do atendente ir para o cliente, a IA
# compara o rascunho com o que ja foi dito na conversa (cliente e equipe) e
# aponta so conflitos claros: data que o cliente disse que nao pode, endereco,
# valor, servicos ou itens diferentes do combinado. Cada aviso precisa citar
# uma mensagem real da conversa; aviso sem citacao conferida e descartado.
# Qualquer falha devolve "sem divergencias": o envio nunca trava por causa dela.
module RottaHub
  class DivergenceCheck
    ENDPOINT = 'https://openrouter.ai/api/v1/chat/completions'.freeze
    MODELS = %w[deepseek/deepseek-v4.1-flash-1017 google/gemini-3.1-flash-lite].freeze
    TIMEOUT = 7
    MAX_DRAFT = 4000
    MAX_ITEMS = 3
    PROMPT = <<~PROMPT.freeze
      Você revisa uma mensagem que um atendente da Rotta Brasil Express (mudanças) está prestes a enviar
      para o cliente no WhatsApp. Compare o RASCUNHO com a CONVERSA e o PERFIL e aponte só CONFLITOS CLAROS
      com algo que já foi dito, por exemplo:
      - o rascunho marca uma data, dia ou horário que o cliente disse que não pode, ou diferente do combinado;
      - endereço, cidade ou bairro diferente do último informado pelo cliente;
      - valor diferente do último orçamento enviado pela equipe ou do valor fechado;
      - serviço (ajudantes, montagem, desmontagem, embalagem) ou item que contradiz o que foi combinado;
      - o rascunho promete algo que a equipe já disse que não faz, ou que o cliente já recusou.
      NÃO aponte: informação nova que não contradiz nada, estilo, cordialidade, erros de digitação,
      algo que o cliente mudou depois e o rascunho acompanha, nem suposições. Vale sempre o que foi dito por
      último. Na dúvida, não aponte.
      Para cada conflito, "said" deve ser uma CITAÇÃO LITERAL curta copiada de uma mensagem da conversa,
      "message_id" o id dessa mensagem, "draft" o trecho literal do rascunho, "topic" uma destas palavras:
      Data, Endereço, Valor, Serviço, Itens, Outro; e "why" uma frase curta em português explicando o conflito.
      Retorne SOMENTE JSON: {"divergences":[{"topic":"Data","draft":"...","said":"...","message_id":123,"why":"..."}]}
      Sem conflito: {"divergences":[]}
    PROMPT

    REVISE_PROMPT = <<~PROMPT.freeze
      Você corrige uma resposta que a assistente de IA da Rotta Brasil Express (mudanças) ia enviar ao cliente
      no WhatsApp. A conferência encontrou CONFLITOS entre o rascunho e o que já foi dito na conversa.
      Reescreva o rascunho corrigindo SÓ os trechos em conflito, para ficar de acordo com o que foi dito por
      último na conversa. Mantenha todo o resto igual: tom, emojis, negrito, quebras de linha e o separador |||.
      Se não for possível saber o certo pela conversa, tire a afirmação em conflito e peça ao cliente para
      confirmar esse ponto. Nunca invente valores, datas ou endereços.
      Retorne SOMENTE JSON: {"text":"rascunho corrigido"}
    PROMPT

    def initialize(conversation, draft, api_key: ENV['OPENROUTER_API_KEY'], http: HTTParty, revise: false)
      @conversation = conversation
      @revise = revise
      @draft = draft.to_s.strip.first(MAX_DRAFT)
      @api_key = api_key.to_s.strip
      @http = http
    end

    def call
      return empty('no_draft') if @draft.length < 6
      return empty('not_configured') if @api_key.blank?

      messages = context
      return empty('no_history') if messages.empty?

      raw = request(messages)
      divergences = verified(parse(raw), messages)
      result = { 'divergences' => divergences, 'checked' => true }
      result['revised'] = revised_text(divergences, messages) if @revise && divergences.any?
      result
    rescue StandardError => e
      Rails.logger.warn("[rotta] conferencia de divergencia conversation=#{@conversation.display_id}: #{e.class} #{e.message.first(120)}")
      empty('error')
    end

    private

    def empty(reason)
      { 'divergences' => [], 'checked' => false, 'reason' => reason }
    end

    def context
      terms = I18n.transliterate(@draft.downcase).scan(/[a-z0-9]{4,}/).uniq.first(20)
      ConversationAi::ProfileContextBuilder.new(conversation: @conversation, character_limit: 18_000, recent_count: 30,
                                                focus_terms: terms, include_transcripts: true).call[:messages]
    end

    def profile
      value = (@conversation.contact&.custom_attributes || {})['rotta_move_profile']
      return {} unless value.is_a?(Hash)

      value.slice('origin', 'destination', 'origin_address', 'destination_address', 'move_date', 'collection_window',
                  'budget_value', 'helpers_origin', 'helpers_destination', 'assembly_items', 'disassembly_items')
    end

    # A IA da Rotta revisa a propria resposta: so os trechos em conflito mudam.
    def revised_text(divergences, messages)
      user = { conflitos: divergences, perfil: profile, rascunho: @draft,
               conversa_recente: messages.last(14).map { |m| { quem: m[:sender], texto: m[:content] } } }
      content = completion([{ role: 'system', content: REVISE_PROMPT }, { role: 'user', content: JSON.generate(user) }], 2500)
      text = JSON.parse(content[/\{.*\}/m].to_s)['text'].to_s.strip
      return nil if text.empty? || text.length < @draft.length * 0.4 || text.length > @draft.length * 2 + 200

      text
    rescue StandardError => e
      Rails.logger.warn("[rotta] revisao de divergencia conversation=#{@conversation.display_id}: #{e.class}")
      nil
    end

    def completion(messages, max_tokens)
      response = @http.post(
        ENDPOINT,
        headers: { 'Content-Type' => 'application/json', 'Authorization' => "Bearer #{@api_key}",
                   'HTTP-Referer' => ENV.fetch('FRONTEND_URL', 'https://atendimento.via-cargo.com'),
                   'X-Title' => 'Chatwoot Rotta Conferencia de divergencia' },
        body: { models: MODELS, temperature: 0, max_tokens: max_tokens, reasoning: { enabled: false },
                response_format: { type: 'json_object' }, messages: messages }.to_json,
        timeout: TIMEOUT + 5
      )
      payload = response.parsed_response
      payload = JSON.parse(payload) if payload.is_a?(String)
      raise "HTTP #{response.code}" unless response.success? && payload.is_a?(Hash)

      payload.dig('choices', 0, 'message', 'content').to_s
    end

    def request(messages)
      user = {
        agora: Time.current.in_time_zone('America/Sao_Paulo').strftime('%d/%m/%Y %H:%M'),
        perfil: profile,
        conversa: messages.map { |m| { id: m[:id], quando: m[:created_at], quem: m[:sender], texto: m[:content] } },
        rascunho: @draft
      }
      response = @http.post(
        ENDPOINT,
        headers: { 'Content-Type' => 'application/json', 'Authorization' => "Bearer #{@api_key}",
                   'HTTP-Referer' => ENV.fetch('FRONTEND_URL', 'https://atendimento.via-cargo.com'),
                   'X-Title' => 'Chatwoot Rotta Conferencia de divergencia' },
        body: { models: MODELS, temperature: 0, max_tokens: 900, reasoning: { enabled: false },
                response_format: { type: 'json_object' },
                messages: [{ role: 'system', content: PROMPT }, { role: 'user', content: JSON.generate(user) }] }.to_json,
        timeout: TIMEOUT
      )
      payload = response.parsed_response
      payload = JSON.parse(payload) if payload.is_a?(String)
      raise "HTTP #{response.code}" unless response.success? && payload.is_a?(Hash)

      payload.dig('choices', 0, 'message', 'content').to_s
    end

    def parse(content)
      Array(JSON.parse(content[/\{.*\}/m].to_s)['divergences'])
    rescue JSON::ParserError
      []
    end

    # So passa o aviso cuja citacao existe de verdade na mensagem indicada.
    def verified(items, messages)
      by_id = messages.index_by { |m| m[:id].to_i }
      items.filter_map do |item|
        next unless item.is_a?(Hash)

        source = by_id[item['message_id'].to_i]
        said = item['said'].to_s.strip
        next if source.nil? || said.length < 4 || !fold(source[:content]).include?(fold(said))

        {
          'topic' => %w[Data Endereço Valor Serviço Itens Outro].include?(item['topic']) ? item['topic'] : 'Outro',
          'draft' => item['draft'].to_s.strip.first(200),
          'said' => said.first(280),
          'said_by' => source[:sender].to_s.include?('cliente') ? 'cliente' : 'equipe',
          'said_at' => source[:created_at],
          'message_id' => source[:id],
          'why' => item['why'].to_s.strip.first(240)
        }
      end.first(MAX_ITEMS)
    end

    def fold(text)
      I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9]+/, ' ').strip
    end
  end
end
