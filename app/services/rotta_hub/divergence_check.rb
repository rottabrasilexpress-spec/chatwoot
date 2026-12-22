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

    CARD_PROMPT = <<~PROMPT.freeze
      Você confere o CARTÃO interno de um orçamento de mudança (que o atendente vai aprovar) contra a conversa
      com o cliente no WhatsApp. Aponte SÓ problemas claros, sempre com uma citação literal da conversa:
      - item ou serviço (montagem, desmontagem, ajudantes, embalagem) que o cliente pediu e NÃO está no cartão;
      - item ou serviço que está no cartão mas o cliente tirou, disse que não precisa ou que já vai desmontado;
      - móvel de montagem/desmontagem diferente do que o cliente pediu;
      - data de coleta, cidade ou endereço diferente do último combinado na conversa.
      Vale sempre o que foi dito por último. Item "ESTIMADO" da calculadora não é erro. Não aponte valores/preço.
      Em "draft" escreva o trecho do cartão (ou "ausente no cartão"). Em "said" copie EXATAMENTE um trecho da
      mensagem citada, em "message_id" o id dela. "topic": Data, Endereço, Serviço, Itens ou Outro. "why": frase curta
      para o atendente, dizendo o que conferir.
      Retorne SOMENTE JSON: {"divergences":[{"topic":"...","draft":"...","said":"...","message_id":0,"why":"..."}]}
      Sem problemas claros: {"divergences":[]}
    PROMPT

    NOTE_LIMIT = 220

    # Linha na conversa quando a trava age; nunca derruba quem chamou.
    def self.note!(conversation, kind, items, actor: nil)
      item = Array(items).first
      return if conversation.nil? || !item.is_a?(Hash) || conversation.try(:rotta_archived?)

      said_at = begin
        Time.zone.parse(item['said_at'].to_s)&.strftime('%d/%m')
      rescue StandardError
        nil
      end
      who = item['said_by'] == 'cliente' ? 'o cliente disse' : 'a equipe disse'
      quote = ->(text) { "“#{text.to_s.squish.truncate(NOTE_LIMIT / 2)}”" }
      head = if kind == :ai_revised
               "🛡️ Trava corrigiu a resposta da Isabela antes de enviar"
             else
               "⚠️ #{actor.presence || 'Atendente'} enviou mesmo com o alerta da trava"
             end
      extra = Array(items).size > 1 ? " (+#{Array(items).size - 1})" : ''
      text = "#{head} · #{item['topic']}: #{quote.call(item['draft'])} × #{who}#{said_at ? " em #{said_at}" : ''} " \
             "#{quote.call(item['said'])}#{extra}"
      conversation.messages.create!(
        account_id: conversation.account_id, inbox_id: conversation.inbox_id, message_type: :activity,
        content: text, content_attributes: { rotta_divergence: { kind: kind.to_s, items: Array(items).first(3) } }
      )
    rescue StandardError => e
      Rails.logger.warn("[rotta] nota da trava conversation=#{conversation&.display_id}: #{e.class} #{e.message.first(120)}")
      nil
    end

    def initialize(conversation, draft, api_key: ENV['OPENROUTER_API_KEY'], http: HTTParty, revise: false, mode: :message)
      @conversation = conversation
      @mode = mode == :card ? :card : :message
      @revise = revise && @mode == :message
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
      if @revise && divergences.any?
        result['revised'] = revised_text(divergences, messages)
        self.class.note!(@conversation, :ai_revised, divergences) if result['revised'].present?
      end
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
        (@mode == :card ? :cartao : :rascunho) => @draft
      }
      response = @http.post(
        ENDPOINT,
        headers: { 'Content-Type' => 'application/json', 'Authorization' => "Bearer #{@api_key}",
                   'HTTP-Referer' => ENV.fetch('FRONTEND_URL', 'https://atendimento.via-cargo.com'),
                   'X-Title' => 'Chatwoot Rotta Conferencia de divergencia' },
        body: { models: MODELS, temperature: 0, max_tokens: 900, reasoning: { enabled: false },
                response_format: { type: 'json_object' },
                messages: [{ role: 'system', content: @mode == :card ? CARD_PROMPT : PROMPT }, { role: 'user', content: JSON.generate(user) }] }.to_json,
        timeout: @mode == :card ? TIMEOUT * 2 : TIMEOUT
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
        next if false_alarm?(item['draft'], said)

        {
          'topic' => %w[Data Endereço Valor Serviço Itens Outro].include?(item['topic']) ? item['topic'] : 'Outro',
          'draft' => item['draft'].to_s.strip.first(200),
          'said' => said.first(280),
          'said_by' => source[:sender].to_s.include?('cliente') ? 'cliente' : 'equipe',
          'said_at' => source[:created_at],
          'message_id' => source[:id],
          'why' => item['why'].to_s.strip.first(240)
        }
      end.first(@mode == :card ? 4 : MAX_ITEMS)
    end

    # 22/12: 23 das 76 correcoes da Isabela eram a dica da casa ("o ideal e o
    # guarda-roupa ir desmontado") contra "Desmontagem: NAO" do pre-orcamento.
    # Uma completa a outra: sem o servico, o cliente leva o movel desmontado.
    ADVICE = /\b(ideal|recomend\w*|sugest\w*|sugir\w*|dica|orienta\w*)\b/
    TAKEN_APART = /\bdesmontad[oa]s?\b/
    OUR_SERVICE = /\b(desmontamos|montamos|fazemos|inclu\w*|nossa equipe|nosso time|montador\w*|a gente (desmonta|monta|faz|leva)|pel[oa]s? (equipe|ajudantes?))\b/
    NO_DISASSEMBLY = /\bdesmontagem (e montagem )?nao\b/
    PAID = /\b(pag[oa]|recebimento|recebemos|recebid[oa])\b/

    def false_alarm?(draft, said)
      return false if @mode == :card

      text = fold(draft)
      quote = fold(said)
      tip = text.match?(ADVICE) && text.match?(TAKEN_APART) && !text.match?(OUR_SERVICE) && quote.match?(NO_DISASSEMBLY)
      tip || just_paid?(draft, said, text, quote)
    end

    # The team marks as paid the parcel the old board showed as pending. Another
    # amount is still a conflict, and the AI never confirms a payment.
    def just_paid?(draft, said, text, quote)
      return false if @revise || !text.match?(PAID) || text.include?('pendente') || !quote.include?('pendente')

      (amounts(draft) - amounts(said)).empty?
    end

    def amounts(text)
      text.to_s.scan(/\d{1,3}(?:\.\d{3})*,\d{2}/)
    end

    def fold(text)
      I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9]+/, ' ').strip
    end
  end
end
