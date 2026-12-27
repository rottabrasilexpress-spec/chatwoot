require 'json'

# 18/12 (Kelvin): liga as fotos que o cliente mandou no chat a cada movel da
# montagem/desmontagem do perfil ("guarda-roupa" -> foto do guarda-roupa).
# Fica em rotta_assembly_photos, separado do perfil e dos anexos gerais: so
# entra foto que a IA reconheceu como um dos moveis listados.
module RottaHub
  class AssemblyPhotoLinker
    KEY = 'rotta_assembly_photos'.freeze
    ENDPOINT = 'https://openrouter.ai/api/v1/chat/completions'.freeze
    # Gemini le varias fotos de uma vez; DeepSeek fica de reserva.
    MODELS = %w[google/gemini-3.1-flash-lite deepseek/deepseek-v4.1-flash-1214].freeze
    BATCH = 8
    MAX_SCAN = 40
    MAX_BYTES = 6_000_000
    PROMPT = <<~PROMPT.freeze
      Você recebe fotos que um cliente da Rotta Brasil Express (mudanças) mandou no WhatsApp e a lista de móveis
      que a equipe vai desmontar ou montar. Para cada foto, diga qual móvel da lista ela mostra.
      Regras:
      - Use exatamente um nome da lista em "item", ou null quando a foto não mostra nenhum deles com clareza
        (outro móvel, cômodo vazio, documento, print, caixas, figurinha).
      - A legenda e o texto que o cliente escreveu perto da foto ajudam ("esse é o guarda-roupa").
      - Na dúvida entre dois móveis parecidos, escolha o que a legenda indicar; sem indicação, null.
      Retorne SOMENTE JSON: {"links":[{"id":123,"item":"Nome da lista ou null"}]}
    PROMPT

    def initialize(conversation, api_key: ENV['OPENROUTER_API_KEY'], http: HTTParty)
      @conversation = conversation
      @contact = conversation.contact
      @api_key = api_key.to_s.strip
      @http = http
    end

    def call
      return if @contact.blank? || @api_key.blank?

      items = furniture
      original = stored
      signature = Digest::SHA1.hexdigest("v2|#{items.sort.join('|')}")
      state = original['signature'] == signature ? original : { 'links' => {}, 'checked' => [], 'signature' => signature }
      if items.empty?
        save(state) unless state == original
        return
      end

      pending = images.reject { |a| state['checked'].include?(a.id) }.first(BATCH)
      return if pending.empty?

      links = classify(items, pending)
      # Falha da IA: as fotos continuam pendentes para a proxima leitura.
      if links.nil?
        state['last_error'] = @error.to_s.first(200)
        state['last_error_at'] = Time.current.iso8601
        return save(state)
      end

      state.delete('last_error')
      pending.each do |attachment|
        state['checked'] << attachment.id
        item = links[attachment.id]
        next if item.blank?

        state['links'][attachment.id.to_s] = { 'item' => item, 'message_id' => attachment.message_id,
                                               'conversation_id' => @conversation.display_id, 'at' => Time.current.iso8601 }
      end
      state['checked'] = state['checked'].last(200)
      save(state)
    end

    private

    def profile
      stored_profile = (@contact.custom_attributes || {})['rotta_move_profile']
      stored_profile.is_a?(Hash) ? stored_profile : {}
    end

    # "• [2] Guarda-roupa (pedido, ainda não orçado)" -> "Guarda-roupa"
    def furniture
      %w[disassembly_items assembly_items].flat_map { |field| profile[field].to_s.split("\n") }.filter_map do |line|
        name = line.sub(/\A[\s•*\-]*/, '').sub(/\A\[\d+\]\s*/, '').sub(/\s*\(.*\)\s*\z/, '').strip
        next if name.blank? || name.match?(/\A(?:a definir|n(?:ã|a)o\b|pendente\b)/i)

        name.first(80)
      end.uniq { |name| name.downcase }
    end

    def stored
      value = (@contact.custom_attributes || {})[KEY]
      value = value.is_a?(Hash) ? value.deep_dup : {}
      value['links'] = {} unless value['links'].is_a?(Hash)
      value['checked'] = Array(value['checked']).map(&:to_i)
      value
    end

    def images
      since = NewMove.since(@contact)
      Attachment.joins(:message)
                .where(messages: { conversation_id: @conversation.id, message_type: Message.message_types[:incoming] })
                .where(since ? ['messages.created_at >= ?', since] : nil)
                .where(file_type: :image)
                .order(created_at: :desc).limit(MAX_SCAN).to_a
    end

    def classify(items, attachments)
      content = [{ type: 'text', text: "Móveis da lista: #{items.to_json}" }]
      attachments.each do |attachment|
        url = data_url(attachment)
        next if url.nil?

        content << { type: 'text', text: "Foto id=#{attachment.id}. #{context_for(attachment.message)}" }
        content << { type: 'image_url', image_url: { url: url } }
      end
      return {} if content.length == 1

      parse(request([{ role: 'system', content: PROMPT }, { role: 'user', content: content }]), items)
    rescue StandardError => e
      @error = "#{e.class}: #{e.message.first(160)}"
      Rails.logger.warn("[rotta] fotos da montagem conversation=#{@conversation.display_id}: #{@error}")
      nil
    end

    def data_url(attachment)
      return unless attachment.file.attached?

      blob = attachment.file.blob
      bytes = begin
        attachment.file.variant(resize_to_limit: [768, 768]).processed.download
      rescue StandardError
        blob.byte_size.to_i <= MAX_BYTES ? blob.download : nil
      end
      return if bytes.blank?

      "data:#{blob.content_type.presence || 'image/jpeg'};base64,#{Base64.strict_encode64(bytes)}"
    rescue StandardError
      nil
    end

    # Legenda e o que o cliente escreveu ate 10 minutos antes ou depois da foto.
    def context_for(message)
      near = @conversation.messages.incoming.where(created_at: (message.created_at - 10.minutes)..(message.created_at + 10.minutes))
                          .where.not(content: [nil, '']).order(:created_at).limit(4).pluck(:content)
      caption = message.content.to_s.squish.first(200)
      text = near.map { |c| c.to_s.squish.first(160) }.join(' | ')
      "Legenda: #{caption.presence || '(sem legenda)'}. Texto do cliente perto: #{text.presence || '(nenhum)'}"
    end

    def request(messages)
      response = @http.post(
        ENDPOINT,
        headers: { 'Content-Type' => 'application/json', 'Authorization' => "Bearer #{@api_key}",
                   'HTTP-Referer' => ENV.fetch('FRONTEND_URL', 'https://atendimento.via-cargo.com'),
                   'X-Title' => 'Chatwoot Rotta Fotos da montagem' },
        body: { models: MODELS, temperature: 0, max_tokens: 2000, reasoning: { enabled: false },
                response_format: { type: 'json_object' }, messages: messages }.to_json,
        timeout: 45
      )
      payload = response.parsed_response
      payload = JSON.parse(payload) if payload.is_a?(String)
      raise "HTTP #{response.code} #{payload.is_a?(Hash) ? payload.dig('error', 'message') : ''}".strip unless response.success? && payload.is_a?(Hash)

      content = payload.dig('choices', 0, 'message', 'content').to_s
      raise "resposta vazia (#{payload['model']})" if content.strip.empty?

      content
    end

    def parse(content, items)
      json = JSON.parse(content[/\{.*\}/m].to_s)
      by_key = items.index_by { |name| fold(name) }
      Array(json['links']).each_with_object({}) do |link, out|
        name = by_key[fold(link['item'])]
        out[link['id'].to_i] = name if name
      end
    end

    def fold(text)
      I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9]+/, ' ').strip
    end

    def save(state)
      @contact.with_lock do
        @contact.update!(custom_attributes: (@contact.reload.custom_attributes || {}).merge(KEY => state))
      end
    end
  end
end
