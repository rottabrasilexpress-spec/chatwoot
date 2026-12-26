require 'json'

# Runs what the model called: reads go back to it at once; texts, actions and
# rules are kept for the answer.
module GlobalAiAssistant
  module Copilot
    class Toolbox
      SEARCH_LIMIT = 30
      SEARCH_CHARS = 24_000
      MAX_FILE_BYTES = 12.megabytes
      FILE_MODELS = %w[anthropic/claude-haiku-5.5 google/gemini-3.8-flash].freeze
      STEPS = {
        'procurar_na_conversa' => 'Procurando na conversa', 'ver_arquivo' => 'Abrindo o arquivo', 'ver_cubagem' => 'Consultando a calculadora',
        'calcular_volume' => 'Calculando o volume', 'ver_followup' => 'Vendo as mensagens automáticas', 'entregar_texto' => 'Montando o texto',
        'aprender' => 'Anotando o que aprendi'
      }.freeze

      Result = Struct.new(:content, :continue, keyword_init: true)

      attr_reader :texts, :actions, :lessons

      def initialize(snapshot:, question:)
        @snapshot = snapshot
        @question = question.to_s
        @proposals = Proposals.new(snapshot)
        @texts = []
        @actions = []
        @lessons = []
      end

      def step(name) = STEPS.fetch(name, 'Preparando a ação')

      # continue: the model needs to see the result before it can finish.
      def call(name, raw)
        args = raw.to_s.strip.empty? ? {} : JSON.parse(raw)
        args = {} unless args.is_a?(Hash)
        return Result.new(content: read(name, args), continue: true) if Tools::READ.include?(name)

        Result.new(content: keep(name, args), continue: false)
      rescue JSON::ParserError
        Result.new(content: 'Erro: os argumentos vieram incompletos. Chame de novo com JSON válido.', continue: true)
      rescue ArgumentError, ActiveRecord::RecordNotFound => e
        Result.new(content: "Erro: #{e.message}", continue: true)
      end

      private

      def keep(name, args)
        case name
        when 'entregar_texto' then keep_text(args)
        when 'aprender' then keep_lesson(args)
        else keep_action(name, args)
        end
      end

      def keep_text(args)
        body = args['texto'].to_s.strip
        raise ArgumentError, 'O texto veio vazio.' if body.empty?

        client = args['para'] != 'equipe'
        body = client ? Wording.whatsapp(body) : Wording.without_ids(body).gsub(/\*\*(.+?)\*\*/m, '*\1*')
        unfilled = body.scan(/\[(?!\d)[A-ZÀ-Ú][A-ZÀ-Ú0-9 \/,-]{2,}\]/).uniq
        raise ArgumentError, "Sobraram campos do modelo: #{unfilled.join(', ')}. Preencha ou escreva \"A confirmar\" e entregue de novo." if unfilled.any?

        title = args['titulo'].to_s.squish.first(80).presence || 'Texto pronto'
        @texts.reject! { |text| text['title'] == title }
        @texts << { 'id' => SecureRandom.hex(6), 'title' => title, 'audience' => client ? 'cliente' : 'equipe', 'body' => body,
                    'warning' => (unknown_values(body) if client) }.compact
        'Entregue no cartão.'
      end

      def keep_action(name, args)
        action = @proposals.build(name, args)
        action['warning'] ||= unknown_values(action.dig('params', 'text')) if action['type'] == 'mensagem'
        @actions.reject! { |item| item['type'] == action['type'] && item['params'] == action['params'] }
        @actions << action
        'Pronto para o agente aprovar no cartão. Ainda não foi feito.'
      end

      def keep_lesson(args)
        @lessons << Memory.check(kind: args['tipo'], title: args['titulo'], body: args['texto'], replaces: args['substitui'])
        'Anotado.'
      end

      # An amount nobody wrote is what costs money: the card says so.
      def unknown_values(text)
        found = Wording.amounts(text)
        return if found.empty?

        unknown = found - known_amounts
        return if unknown.empty?

        list = unknown.first(3).map { |cents| Wording.brl(cents / 100.0) }.join(', ')
        "#{list} não #{unknown.one? ? 'aparece' : 'aparecem'} na conversa. Confira antes de usar."
      end

      def known_amounts
        @known_amounts ||= begin
          sources = @snapshot.all_messages.select { |message| message[:team] }.pluck(:text) + @snapshot.to_h[:profile] + @snapshot.to_h[:freights].flatten
          Wording.amounts([*sources, @question].join("\n"))
        end
      end

      def read(name, args)
        case name
        when 'procurar_na_conversa' then search(args)
        when 'ver_arquivo' then look_at(args)
        when 'ver_cubagem' then cubage
        when 'calcular_volume' then volume(args)
        when 'ver_followup' then follow_up
        end
      end

      def search(args)
        words = Array(args['palavras']).map { |word| Wording.fold(word).strip }.reject(&:empty?)
        from = args['de'].presence && Date.iso8601(args['de'])
        to = args['ate'].presence && Date.iso8601(args['ate'])
        found = @snapshot.all_messages.select do |message|
          day = Date.strptime(message[:at].first(10), '%d/%m/%Y')
          next false if (from && day < from) || (to && day > to)

          words.empty? || words.any? { |word| Wording.fold(message[:text]).include?(word) }
        end
        return 'Nada encontrado.' if found.empty?

        lines = found.last(SEARCH_LIMIT).map { |message| "[#{message[:at]}, n #{message[:id]}] #{message[:from]}: #{message[:text]}" }
        "#{found.size} mensagens.\n#{lines.join("\n")}".first(SEARCH_CHARS)
      rescue Date::Error
        raise ArgumentError, 'Data inválida. Use AAAA-MM-DD.'
      end

      def look_at(args)
        message = @snapshot.conversation.messages.find(args['mensagem_id'].to_i)
        files = message.attachments.select { |file| file.file.attached? }.first(4)
        raise ArgumentError, 'Esta mensagem não tem arquivo.' if files.empty?

        files.map { |file| read_file(file, args['pergunta'].to_s) }.join("\n")
      end

      def read_file(file, question)
        blob = file.file.blob
        raise ArgumentError, 'O arquivo é grande demais para abrir aqui.' if blob.byte_size > MAX_FILE_BYTES
        return "Áudio: #{listen(blob)}" if file.file_type == 'audio'

        type = blob.content_type.to_s.split(';').first.to_s
        raise ArgumentError, "Não consigo ler arquivos #{type}." unless type.start_with?('image/') || type == 'application/pdf'

        FileReader.new(FILE_MODELS).call(bytes: blob.download, type: type, name: blob.filename.to_s, question: question)
      end

      def listen(blob)
        blob.open { |io| Rotta::OpenRouterTranscriber.new.transcribe(file: io, filename: blob.filename.to_s) }
      rescue Rotta::OpenRouterTranscriber::Error
        raise ArgumentError, 'Não consegui ouvir este áudio agora.'
      end

      def cubage
        data = RottaHub::QuoteCubage.new(@snapshot.contact).call
        check = RottaHub::CubageCheck.saved_for(@snapshot.contact)&.slice('m3', 'vehicle', 'at')
        return 'A calculadora não tem orçamento deste cliente.' unless (data && data['found']) || check

        JSON.generate(data.to_h.merge('recalculada_pela_equipe' => check).compact).first(9000)
      end

      def volume(args)
        now = measure(args['itens'])
        lines = ["Lista atual: #{describe(now)}"]
        if args['itens_antes'].present?
          before = measure(args['itens_antes'])
          lines << "Lista antiga: #{describe(before)}"
          if before['mounted_m3'].positive?
            ratio = now['mounted_m3'] / before['mounted_m3']
            lines << "Variação do volume: #{format('%+.1f', (ratio - 1) * 100).tr('.', ',')}%"
            lines << "Valor proporcional ao volume (simulação interna): #{Wording.brl(args['valor_atual'].to_f * ratio)}" if args['valor_atual'].to_f.positive?
          end
        end
        lines.join("\n")
      end

      def measure(items)
        list = Array(items).map(&:to_s).reject(&:blank?).first(150)
        raise ArgumentError, 'A lista de itens está vazia.' if list.empty?

        parsed = RottaCalculator::PreBudgetParser.new(reading_text: '', inventory: { 'text' => list.join("\n") }).call
        RottaCalculator::InventoryResolver.new.call(parsed.dig('inventory', 'items'))
      end

      def describe(result)
        unknown = result['items'].select { |item| item['manual_review'] }.pluck('name')
        text = "#{format('%.2f', result['mounted_m3']).tr('.', ',')} m³, #{result['item_count']} volumes"
        unknown.any? ? "#{text}. Sem medida no catálogo (não entraram na conta): #{unknown.join(', ')}" : text
      end

      def follow_up
        list = FollowUpAdapter.list
        return 'O painel de mensagens automáticas não respondeu agora.' if list['available'] == false

        jobs = Array(list['jobs']).select { |job| job['conversation_id'].to_s == @snapshot.conversation.display_id.to_s }
        return 'Nenhuma mensagem automática programada para este cliente.' if jobs.empty?

        JSON.generate(jobs.first(3).map { |job| job.slice('current_label', 'next_label', 'status', 'scheduled_at') })
      end
    end
  end
end
