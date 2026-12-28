# The last check of an answer of the assistant: without a contract nothing is
# scheduled, so she cannot say that it is. No AI here, so it does not fail with
# it: the sentence leaves and the truth goes in its place.
module RottaHub
  class ContractLock
    SCHEDULED = /
      \b(?:coleta|mudanca|data|agenda|retirada|transporte|frete|dia)\ (?:\w+\ ){0,4}(?:marcad|agendad|confirmad|programad|reservad|garantid)[oa]s?\b|
      \b(?:esta|ta|ficou|fica|segue|deixei|deixo|deixamos)\ (?:\w+\ ){0,2}(?:agendad|confirmad|reservad|garantid)[oa]s?\b|
      \b(?:marcad|agendad|confirmad|programad|reservad|garantid)[oa]s?\ (?:\w+\ ){0,2}(?:para|pra|pro)\ (?:o\ )?(?:dia|amanha|hoje)\b|
      \btudo\ (?:fechado|agendado|reservado|confirmado)\b
    /x
    # Said to who already sent everything, these also sound like "it is done".
    BELIEVED = /
      \b(?:coleta|mudanca|data|retirada)\ (?:\w+\ ){0,4}(?:prevista|combinada|de\ pe)\b|\btudo\ certo\b|
      \b(?:e\ so|so|basta)\ aguardar\b|\b(?:nos\ vemos|ate)\ (?:amanha|dia\ \d)
    /x
    # Conditions and denials tell the truth: "só fica reservada depois do contrato".
    HONEST = /
      \b(?:so|somente|apenas)\ (?:fica|ficam|sera|vai|conseguimos|consigo|da|e\ (?:confirmad|reservad|garantid))|\b(?:depois|apos|antes|mediante)\b|
      \bquando\b|\bassim\ que\b|\bse\ (?:voce|vc|quiser|for|o|a|eu|der)\b|\bpara\ (?:deixar|garantir|reservar|confirmar|ficar)\b|\bpra\ (?:deixar|garantir|reservar|confirmar|ficar)\b|
      \bnao\ (?:\w+\ )?(?:esta|ta|fica|ficou|foi|temos|tem|consta|posso|consigo|da|garant\w*|confirm\w*|prometo)\b|\bsem\ (?:o\ )?contrato\b|\bprecisa\b|\bsinal\b|\bcom\ o\ contrato\b|\b(?:valor|preco|orcamento|proposta)\b
    /x
    PIECES = /((?<=[.!?])\s+|\n+|\|\|\|)/
    WAITING_TEXT = 'A data só fica reservada depois do contrato assinado, e o seu ainda não foi feito. Já pedi pra equipe ver isso com você.'.freeze
    # Still choosing: the day was only written down.
    AS_NOTED = /\b(?:marcad|agendad|confirmad|programad|reservad|garantid)([oa]s?)\b/i
    LOG_KEY = 'caio_sem_contrato'.freeze

    def initialize(conversation, state: nil)
      @conversation = conversation
      @state = state || ContractState.new(conversation)
    end

    # The corrected text, or nil when there is nothing wrong with it.
    def fix(text)
      pieces = text.to_s.split(PIECES)
      wrong = pieces.select { |piece| suspicious?(piece) }
      return if wrong.empty? || @state.made?

      wrong = wrong.select { |piece| promise?(piece) }
      return if wrong.empty?

      return pieces.map { |piece| wrong.include?(piece) ? noted(piece) : piece }.join unless @state.waiting?

      note!(wrong.first)
      call_caio
      rewrite(pieces, wrong, WAITING_TEXT)
    end

    private

    def suspicious?(piece)
      plain = plain_of(piece)
      (plain.match?(SCHEDULED) || plain.match?(BELIEVED)) && !piece.include?('?') && !plain.match?(HONEST)
    end

    def promise?(piece)
      plain = plain_of(piece)
      plain.match?(SCHEDULED) || (@state.waiting? && plain.match?(BELIEVED))
    end

    def noted(piece)
      piece.gsub(AS_NOTED) { |word| "#{word.match?(/\A\p{Lu}/) ? 'A' : 'a'}notad#{word[/[oa]s?\z/i].downcase}" }
           .sub(/\btudo (?:fechado|anotado)\b/i, 'tudo anotado')
    end

    # The truth is said once, in the place of the first wrong sentence.
    def rewrite(pieces, wrong, truth)
      told = false
      fixed = pieces.map do |piece|
        next piece unless wrong.include?(piece)
        next '' if told

        told = true
        truth
      end
      fixed.join.gsub(/[ \t]{2,}/, ' ').gsub(/\n{3,}/, "\n\n").gsub(/(?:\|\|\|\s*){2,}/, '|||').sub(/\s*\|\|\|\s*\z/, '').strip
    end

    def plain_of(text)
      I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9]+/, ' ').strip
    end

    def note!(piece)
      return if @conversation.try(:rotta_archived?)

      @conversation.messages.create!(
        account_id: @conversation.account_id, inbox_id: @conversation.inbox_id, message_type: :activity,
        content: "🛡️ Trava corrigiu a Isabela antes de enviar · ela ia dizer “#{piece.squish.truncate(110)}”, mas não existe contrato feito"
      )
    rescue StandardError => e
      Rails.logger.warn("[rotta] nota sem contrato conversation=#{@conversation&.display_id}: #{e.class}")
    end

    def call_caio
      message = @conversation.messages.where(message_type: :incoming, private: false).reorder(id: :desc).first
      return unless message

      outcome = Rotta::AutomaticLabels::CaioDecision.no_contract(@state, message)
      Rotta::AutomaticLabels::Processor.new(message).call_caio(outcome, LOG_KEY)
    rescue StandardError => e
      Rails.logger.error("[rotta] sem contrato: aviso ao Caio conversation=#{@conversation&.display_id} #{e.class}")
    end
  end
end
