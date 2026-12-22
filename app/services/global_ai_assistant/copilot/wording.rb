# Small fixes on what the model writes, so the team never sees internals.
module GlobalAiAssistant
  module Copilot
    module Wording
      MESSAGE_ID = /(?:mensagem|mensagens|msg|id)?\s*#\d{5,}/i
      # "(#270862)", "(#270774, #270775)", "[mensagem #270862]"
      WRAPPED_IDS = %r{\s*[(\[]\s*#{MESSAGE_ID}(?:\s*(?:,|/|e)\s*#{MESSAGE_ID})*\s*[)\]]}i
      MONEY = /R\$\s*(\d{1,3}(?:\.\d{3})+(?:,\d{1,2})?|\d+(?:,\d{1,2})?)/

      AI_COMMAND = /[ \t]*\n?[ \t]*\batt\b[\s.,;:!-]*(?:equipe\s+)?rot+a(?:\s+brasil(?:\s+express)?)?[ \t.!]*/i

      # What the calculator signs its messages with (n8n). Only it does: the
      # assistant reads the text without it, so a draft never copies it.
      FINANCE_SIGNATURE = /\A\s*>\s*(?:💼\s*)?\*?Setor Financeiro\*?[ \t]*(?:\r?\n>[^\n]*)?(?:\r?\n|\z)\s*/

      module_function

      def finance?(text)
        text.to_s.match?(FINANCE_SIGNATURE)
      end

      def unsigned(text)
        text.to_s.sub(FINANCE_SIGNATURE, '')
      end

      # Ids of messages mean nothing to who reads the chat.
      def clean(text)
        without_ids(text).strip
      end

      def without_ids(text)
        text.to_s.gsub(WRAPPED_IDS, '').gsub(/[ \t]*#\d{5,}\b/, '')
      end

      # A text for WhatsApp: one asterisk for bold, no markdown headings. It
      # never carries "att, Rotta": that is the command that turns Isabela on.
      def whatsapp(text)
        clean(text).gsub(AI_COMMAND, '').strip.gsub(/\*\*(.+?)\*\*/m, '*\1*').gsub(/^\#{1,4}\s+(.+)$/, '*\1*')
      end

      # The amounts of a text in cents, so "R$ 1.200" and "R$ 1.200,00" match.
      def amounts(text)
        text.to_s.tr("\u00A0", ' ').scan(MONEY).flatten.map { |value| cents(value) }.uniq
      end

      def cents(value)
        whole, fraction = value.delete('.').split(',')
        (whole.to_i * 100) + fraction.to_s.ljust(2, '0').first(2).to_i
      end

      def brl(value)
        whole, fraction = format('%.2f', value).split('.')
        "R$ #{whole.reverse.scan(/\d{1,3}/).join('.').reverse},#{fraction}"
      end

      def fold(value)
        I18n.transliterate(value.to_s).downcase
      end

      def key(value)
        fold(value).gsub(/[^a-z0-9]/, '')
      end
    end
  end
end
