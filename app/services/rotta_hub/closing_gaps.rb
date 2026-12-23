# Pendencias que a Isabela precisa resolver antes do fechamento: montagem ou
# desmontagem pedida sem dizer quais moveis, e caixas sem quantidade. Le o
# perfil da mudanca (atualizado pela IA a cada mensagem) e o ultimo orcamento
# da calculadora. Nunca derruba o atendimento: qualquer falha devolve vazio.
module RottaHub
  class ClosingGaps
    MARKS = /\A(?:[\s\u2705\u274C\u2714\u2716\u2611\u274E•*·-]|\uFE0F)+/u
    GENERIC = /\A(?:os |as |uns |umas )?(?:m[óo]veis|tudo|todos|todas|alguns|algumas|coisas|itens|o que (?:precisar|for preciso)|a definir|quais|v[áa]rios)\b/i
    PENDING = /a definir|ainda n(?:ã|a)o (?:disse|informou|falou)|n(?:ã|a)o informad|pendente|a confirmar|n(?:ã|a)o especificad/i
    SERVICES = { 'disassembly_items' => 'DESMONTAGEM na origem', 'assembly_items' => 'MONTAGEM no destino' }.freeze

    def initialize(conversation)
      @conversation = conversation
      @contact = conversation&.contact
    end

    def call
      return empty if @contact.nil?

      gaps = SERVICES.filter_map { |field, label| service_gap(profile[field], label) }
      gaps << box_gap
      gaps.compact!
      { 'gaps' => gaps, 'text' => text_for(gaps) }
    rescue StandardError => e
      Rails.logger.warn("[rotta] pendencias do fechamento conversation=#{@conversation&.display_id}: #{e.class}")
      empty
    end

    private

    def empty
      { 'gaps' => [], 'text' => '' }
    end

    def profile
      @profile ||= begin
        value = (@contact.custom_attributes || {})['rotta_move_profile']
        value.is_a?(Hash) ? value : {}
      end
    end

    def service_gap(value, label)
      text = value.to_s.strip
      return if text.empty?

      first = text.lines.first.to_s.sub(MARKS, '').strip
      return if first.match?(/\A(?:n(?:ã|a)o|nenhum|nenhuma|nada)\b/i)

      pieces = furniture(text)
      return unless pieces.empty? || text.match?(PENDING)

      noted = text.sub(/\A[\s•*-]+/, '').squish.truncate(90)
      "#{label}: o cliente pediu, mas não disse QUAIS móveis (anotado: “#{noted}”). " \
        'Pergunte o nome de cada móvel.'
    end

    def furniture(text)
      text.lines.flat_map do |raw|
        line = raw.sub(/\A[\s•*-]*/, '').sub(MARKS, '').strip
        line = line.sub(/\Asim\b[\s:→>–—-]*/i, '')
        next [] if line.empty? || line.match?(/\An(?:ã|a)o precisa/i)

        line.split(/\s*[,;]\s*|\s+e\s+(?=\D)/i)
      end.map { |piece| piece.gsub(/\(.*?\)/, '').sub(/\A\[\d+\]\s*/, '').strip }
          .reject { |piece| piece.empty? || piece.match?(GENERIC) || piece.match?(PENDING) }
    end

    def box_gap
      quote = RottaHub::QuoteCubage.new(@contact).call || {}
      line = Array(quote['items']).map(&:to_s).find { |item| item.match?(/caixa/i) }
      estimated = line&.match?(/estimad/i) ||
                  Array(quote['item_cubage']).any? { |row| row.is_a?(Hash) && row['estimated'] && row['name'].to_s.match?(/caixa/i) }
      return box_from_profile unless estimated

      count = line.to_s[/\[(\d+)\]/, 1]
      "CAIXAS: o cliente não disse a quantidade; a calculadora estimou#{count ? " #{count.to_i}" : ''}. " \
        'Pergunte quantas caixas (pode ser aproximado).'
    end

    def box_from_profile
      items = profile['items'].to_s
      return unless items.match?(/caixa/i)

      box_lines = items.lines.select { |item| item.match?(/caixa/i) }
      return unless box_lines.any? { |item| item.match?(/pendente|\?/i) || !item.match?(/\d/) }

      'CAIXAS: o cliente citou caixas sem dizer quantas. Pergunte a quantidade (pode ser aproximada).'
    end

    def text_for(gaps)
      return '' if gaps.empty?

      "PENDÊNCIAS ANTES DO FECHAMENTO (do perfil da mudança; confira na conversa, pergunte o que faltar e " \
        "não diga a frase do contrato enquanto houver pendência):\n#{gaps.map { |gap| "- #{gap}" }.join("\n")}"
    end
  end
end
