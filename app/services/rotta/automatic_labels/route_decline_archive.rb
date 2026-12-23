# Archives a client the company has just told it does not serve: a move inside
# one city, or between cities too close to each other (up to 20 minutes). The
# sentence comes from the assistant ("Rota que a gente NÃO atende"), or from the
# calculator, which measures the route of every pre-quote.
#
# Runs DELAY after the message. A thanks, a goodbye or silence: archived. A
# client who goes on writing (corrects the city, insists) stays with the
# assistant, and is looked at once more RECHECK later: archived unless the
# assistant is collecting data or sent a pre-quote meanwhile.
# An archived client who writes again goes back by himself (see ArchiveResume).
class Rotta::AutomaticLabels::RouteDeclineArchive < Rotta::AutomaticLabels::RejectionArchive
  DELAY = 2.minutes
  RECHECK = 30.minutes
  # On the recheck, a client who wrote this recently is still talking.
  STILL_TALKING = 10.minutes
  KEY = 'route_decline_archive'.freeze
  SENTENCE = /fica\s+fora\s+do\s+nosso\s+atendimento/i
  ROUTE = /mesma\s+cidade|cidades\s+muito\s+pr[ÓóOo]ximas|interestadua/i
  FINAL_QUOTE = 'or[çc]amento (final|atualizado)[[:space:]]*[-—][[:space:]]*rotta'.freeze
  PRE_QUOTE = /pr[ÉéEe][-\s]or[ÇçCc]amento/i

  def self.candidate?(message)
    return false unless message.message_type == 'outgoing' && !message.private?
    return false if message.conversation.nil? || message.conversation.rotta_archived?

    content = message.content.to_s
    content.match?(SENTENCE) && content.match?(ROUTE) && content.exclude?('?')
  end

  # recheck: the second look, RECHECK after the first one.
  def initialize(message, recheck: false)
    super(message, classifier: nil)
    @recheck = recheck
  end

  # :continued when the client went on writing and a second look is due.
  def call
    return unless @conversation && @account
    return if @account.rotta_automatic_label_logs.exists?(event_key: event_key)

    @conversation.with_lock do
      reason = blocked_reason
      next :continued if reason == 'cliente_continuou' && !@recheck
      next skip(reason) if reason

      archive
    end
  end

  private

  # nil when the conversation may be archived.
  def blocked_reason
    @conversation.reload
    return 'ja_arquivado' if @conversation.rotta_archived?
    return 'nao_entregue' if @message.reload.status == 'failed'
    return 'etiqueta_de_atendimento' if canonical_labels(@conversation).intersect?(BLOCKING_LABELS)
    return 'canal_nao_suportado' unless @conversation.inbox&.channel_type == 'Channel::Api'
    return 'tem_orcamento' if final_quote?
    return 'atendimento_humano' if later_company_messages.any? { |message| human?(message) }
    return 'outra_conversa_em_atendimento' if other_conversation_in_service?
    return 'cliente_continuou' if @recheck ? going_on? : !later_client_messages_idle?

    nil
  end

  # The assistant asked something or sent a pre-quote after the refusal (the
  # route was another one), or the client wrote just now.
  def going_on?
    return true if later_company_messages.any? { |message| message.content.to_s.match?(PRE_QUOTE) || message.content.to_s.include?('?') }

    later_messages.where(message_type: :incoming, private: false).where('messages.created_at > ?', STILL_TALKING.ago).exists?
  end

  def final_quote?
    @conversation.messages.where(message_type: :outgoing, private: false).where.not(status: :failed)
                 .where('content ~* ?', FINAL_QUOTE).exists?
  end

  def archive
    archived_title = ARCHIVED_LABELS.lazy.filter_map { |slug| account_label_title(slug) }.first
    raise 'Etiqueta arquivado não foi encontrada nesta conta.' unless archived_title

    previous = @conversation.label_list.to_a
    attributes = (@conversation.additional_attributes || {}).deep_dup
    attributes['rotta_route_decline'] = { 'message_id' => @message.id, 'archived_at' => Time.current.iso8601 }
    @conversation.additional_attributes = attributes
    @conversation.update_labels([archived_title])
    @conversation.reload
    raise 'A confirmação autoritativa das etiquetas falhou.' unless @conversation.rotta_archived?

    record('applied', 'labels' => @conversation.label_list.to_a, 'anteriores' => previous, 'reconferido' => @recheck)
  end
end
