require 'json'

# "Recalcular" of the cubage in the move profile: measures the item list again,
# item by item, apart from the calculator. The AI matches each line to the
# calculator's own table of measures and gives the typical size of the piece; the
# sums are always done here. A piece that is not in the table takes the AI's
# size, and a table measure that is clearly too small is raised to it. Nothing is
# ever lowered (Kelvin: "nunca pode errar para menos"), and no price changes.
#
# The result is kept in the contact, tied to the text of the list: another list
# makes it void by itself.
module RottaHub
  class CubageCheck
    KEY = 'rotta_cubage_check'.freeze
    ENDPOINT = 'https://openrouter.ai/api/v1/chat/completions'.freeze
    MODELS = %w[deepseek/deepseek-v4.1-flash-1214 google/gemini-3.1-flash-lite].freeze
    TIMEOUT = 40
    MAX_LINES = 150
    # The calculator's own margins and trucks.
    MOUNTED_MARGIN = 1.12
    DISASSEMBLED_MARGIN = 1.20
    DOUBT_MARGIN = 1.10
    VEHICLES = [['Fiorino / Saveiro', 3], ['Van / Kombi', 10], ['HR / Bongo / Utilitário', 14], ['VUC', 23], ['Caminhão 3/4', 30],
                ['Caminhão toco', 45], ['Caminhão bitruck', 70], ['Carreta baú', 110]].freeze
    TOO_BIG = 'Acima da capacidade operacional, revisar'.freeze
    # A table measure is only raised when the AI's is well above it, and never to
    # more than this many times: beyond that it is the AI that is wrong.
    OUTDATED = 1.25
    MAX_RAISE = 2.0
    MAX_UNIT_M3 = 20.0
    BOXES = 'Caixas/Sacos grandes'.freeze

    PROMPT = <<~PROMPT.freeze
      Você mede a carga de mudanças residenciais no Brasil. Recebe "linhas" (a lista de itens, cada uma com um número "n") e "tabela" (nomes com medida conhecida).
      Responda só um JSON: {"itens":[{"n":1,"nome":"Geladeira duplex","quantidade":1,"quantidade_informada":true,"tabela":"Geladeira duplex","desmontado":false,"altura_cm":180,"largura_cm":70,"profundidade_cm":75,"certeza":"alta"}]}
      Regras:
      - Todas as linhas precisam aparecer, na ordem. Uma linha com vários móveis diferentes ("mesa com 6 cadeiras") vira vários itens com o mesmo n. Nunca conte o mesmo móvel duas vezes nem invente móvel.
      - "[02] Cadeira" quer dizer quantidade 2. Sem número na linha, use 1 e marque quantidade_informada=false, a não ser que a frase deixe claro que é um só.
      - "tabela": o nome EXATO da tabela que corresponde ao móvel, com o tamanho mais próximo. Sem correspondência clara, deixe vazio. Tamanho de cama, sofá, TV, geladeira ou guarda-roupa não informado: use o nome genérico da tabela. Toda caixa, sacola, saco ou mala comum é "#{BOXES}".
      - "desmontado": true só quando a linha diz que o móvel já está ou vai desmontado.
      - altura_cm, largura_cm e profundidade_cm: medidas externas típicas, no Brasil de hoje, de UMA unidade montada e do tamanho descrito, do jeito que ocupa espaço no caminhão. Medida escrita na linha vale mais que a típica. Na dúvida entre dois tamanhos, use o maior.
      - "certeza": "baixa" quando o tamanho pode variar muito ou a descrição é vaga.
      - Linha que não é um objeto (título, serviço, observação): devolva {"n":3,"ignorar":true}.
    PROMPT

    class Error < StandardError; end

    class << self
      # The words of the list, without what does not change it.
      def list_key(text)
        text.to_s.unicode_normalize(:nfkc).downcase.gsub(/[^[:alnum:]]+/, ' ').strip
      end

      def saved_for(contact)
        value = contact.custom_attributes.to_h[KEY]
        value if value.is_a?(Hash) && value['m3'].to_f.positive?
      end

      def vehicle_for(cubage)
        VEHICLES.find { |_name, capacity| cubage <= capacity * 0.85 }&.first || TOO_BIG
      end
    end

    def initialize(contact, list, quote: nil, api_key: ENV.fetch('OPENROUTER_API_KEY', nil), http: HTTParty)
      @contact = contact
      @list = list.to_s
      @quote = quote.to_h
      @api_key = api_key.to_s.strip
      @http = http
    end

    def call
      raise Error, 'A lista de itens está vazia.' if lines.empty?
      raise Error, "A lista tem mais de #{MAX_LINES} linhas." if lines.size > MAX_LINES
      raise Error, 'A IA não está configurada no chat.' if @api_key.blank?

      rows = measured(answer)
      cubage = rows.sum { |row| row['m3'] }.round(2)
      { 'm3' => cubage, 'vehicle' => self.class.vehicle_for(cubage), 'items' => rows, 'list_key' => self.class.list_key(@list),
        'at' => Time.current.iso8601 }
    end

    def save!(result)
      # rubocop:disable Rails/SkipsModelValidations
      Contact.where(id: @contact.id).update_all(
        ["custom_attributes = jsonb_set(COALESCE(custom_attributes, '{}'::jsonb), '{#{KEY}}', ?::jsonb, true)", result.to_json]
      )
      # rubocop:enable Rails/SkipsModelValidations
      result
    end

    private

    def lines
      @lines ||= @list.split("\n").map { |line| line.gsub(/\A[\s•*\-–]+/, '').strip }.grep(/[[:alpha:]]/)
    end

    # An answer with a line missing would measure less than there is: ask once
    # more, starting with the other model, and rather give no number than a small
    # one.
    def answer
      [MODELS, MODELS.reverse].each do |models|
        items = ask(models)
        return items if complete?(items)
      end
      raise Error, 'A IA não conseguiu medir a lista inteira. Tente de novo.'
    end

    def complete?(items)
      return false unless items.is_a?(Array) && items.all?(Hash)

      (1..lines.size).all? { |number| items.any? { |item| item['n'].to_i == number && (item['ignorar'] == true || usable?(item)) } } &&
        items.any? { |item| item['ignorar'] != true } && items.all? { |item| item['ignorar'] == true || usable?(item) } && counted?(items)
    end

    # The number written in the line is the one that counts: "[12] Caixas".
    def counted?(items)
      lines.each_with_index.all? do |line, index|
        written = written_quantity(line)
        written.nil? || items.any? { |item| item['n'].to_i == index + 1 && item['ignorar'] != true && item['quantidade'].to_i >= written }
      end
    end

    def written_quantity(line)
      line[/\A\[\s*(\d{1,3})\s*\]/, 1]&.to_i || line[/\A(\d{1,3})\s*[x×]\s/i, 1]&.to_i
    end

    def usable?(item)
      item['nome'].to_s.strip.present? && item['quantidade'].to_i.between?(1, 999) && (entry_of(item) || sized(item).positive?)
    end

    def entry_of(item)
      name = RottaCalculator::InventoryCatalog.normalize(item['tabela'])
      name.present? ? table[name] : nil
    end

    def table
      @table ||= RottaCalculator::InventoryCatalog.all.index_by { |entry| RottaCalculator::InventoryCatalog.normalize(entry.name) }
    end

    def sized(item)
      sides = %w[altura_cm largura_cm profundidade_cm].map { |side| item[side].to_f }
      return 0.0 unless sides.all? { |side| side.between?(1, 700) }

      volume = sides.reduce(:*) / 1_000_000
      volume <= MAX_UNIT_M3 ? volume : 0.0
    end

    def measured(items)
      items.reject { |item| item['ignorar'] == true }.map { |item| row(item) }
    end

    def row(item)
      entry = entry_of(item)
      quantity = item['quantidade'].to_i
      folded = folded?(item, entry, quantity)
      unit, source = unit_of(item, entry, folded)
      volume = quantity * unit * (folded ? DISASSEMBLED_MARGIN : MOUNTED_MARGIN)
      doubt = item['quantidade_informada'] == false || (entry.nil? && item['certeza'] != 'alta')
      volume *= DOUBT_MARGIN if doubt
      result = { 'name' => item['nome'].to_s.strip.first(120), 'quantity' => quantity, 'm3' => [volume.round(2), 0.01].max, 'source' => source }
      result['table_m3'] = (quantity * entry.mounted_m3 * MOUNTED_MARGIN).round(2) if source == 'raised'
      result['doubt'] = true if doubt
      result
    end

    # 'table', 'raised' (the table's measure was too small) or 'ai' (not in it).
    # Boxes keep the size decided by the team, and a piece taken apart keeps the
    # table's: the AI only knows it assembled.
    def unit_of(item, entry, folded)
      size = sized(item)
      return [size, 'ai'] if entry.nil?
      return [entry.disassembled_m3, 'table'] if folded
      return [entry.mounted_m3, 'table'] if entry.name == BOXES || size < entry.mounted_m3 * OUTDATED

      [[size, entry.mounted_m3 * MAX_RAISE].min, 'raised']
    end

    # Taken apart when the line says so, or when the calculator already measured
    # this same piece that way from what the client said in the conversation.
    def folded?(item, entry, quantity)
      return false unless entry&.disassemblable
      return true if item['desmontado'] == true

      name = RottaCalculator::InventoryCatalog.normalize(item['nome'])
      before = Array(@quote['item_cubage']).find do |old|
        old.is_a?(Hash) && RottaCalculator::InventoryCatalog.normalize(old['name']) == name && old['quantity'].to_i == quantity
      end
      before.present? && (before['m3'].to_f - (quantity * entry.disassembled_m3 * DISASSEMBLED_MARGIN)).abs < 0.02
    end

    def ask(models)
      user = { linhas: lines.each_with_index.map { |line, index| { n: index + 1, texto: line.first(300) } }, tabela: table.values.map(&:name) }
      response = @http.post(
        ENDPOINT,
        headers: { 'Content-Type' => 'application/json', 'Authorization' => "Bearer #{@api_key}",
                   'HTTP-Referer' => ENV.fetch('FRONTEND_URL', 'https://atendimento.via-cargo.com'), 'X-Title' => 'Chatwoot Rotta Cubagem' },
        body: { models: models, temperature: 0, max_tokens: 12_000, reasoning: { enabled: false }, response_format: { type: 'json_object' },
                messages: [{ role: 'system', content: PROMPT }, { role: 'user', content: JSON.generate(user) }] }.to_json,
        timeout: TIMEOUT
      )
      payload = response.parsed_response
      payload = JSON.parse(payload) if payload.is_a?(String)
      raise Error, 'A IA não respondeu agora. Tente de novo.' unless response.success? && payload.is_a?(Hash)

      JSON.parse(payload.dig('choices', 0, 'message', 'content').to_s[/\{.*\}/m].to_s)['itens']
    rescue JSON::ParserError
      nil
    rescue Net::OpenTimeout, Net::ReadTimeout, SocketError, Errno::ECONNREFUSED, Errno::ECONNRESET, OpenSSL::SSL::SSLError => e
      Rails.logger.warn("[rotta] cubagem recalculada contact=#{@contact.id}: #{e.class}")
      raise Error, 'A IA não respondeu agora. Tente de novo.'
    end
  end
end
