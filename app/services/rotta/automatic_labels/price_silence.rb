# A client said the value is high, the assistant asked what they had in mind and
# they never answered: the request never reached the calculator (12 clients in
# December 2026), because n8n waits for that answer. The same for a client who
# only said that the value is too high and thanked. After WAIT of silence it
# goes without the number: KELVIN on the conversation, and the calculator opens
# a card for it in about two minutes, as it does when the team puts the label.
class Rotta::AutomaticLabels::PriceSilence
  WAIT = 2.hours
  KEY = 'price_silence'.freeze
  # Stages of a client who already has a quote and is not with a person.
  STAGES = (Rotta::AutomaticLabels::Processor::BUDGET_STAGES - %w[kelvin mudanca-futura]).freeze
  BLOCKING = %w[kelvin caio-atencao mudanca-futura emitir-contrato clientes-fechados finalizados arquivado arquivados].freeze
  QUOTE = 'or[çc]amento (final|atualizado)[[:space:]]*[-—][[:space:]]*rotta'.freeze
  FINAL_QUOTE = /or[çc]amento (final|atualizado)\s*[-—]\s*rotta/i
  AUTHOR = 'Isabela'.freeze

  Rules = Rotta::AutomaticLabels::CaioRules
  Rejection = Rotta::AutomaticLabels::RejectionArchive

  ASKED = /
    \b(?:qual|quanto|que)\b[^.!?]{0,60}\b(?:valor|preco|caberia|em\ mente|imaginava|esperava)\b[^?]{0,90}\?|
    \b(?:valor|preco)\b[^.!?]{0,50}\b(?:em\ mente|imaginava|esperava|caberia|pensando|pensou)\b[^?]{0,60}\?
  /x
  OBJECTION = /
    \bdescont\w*|\bcar[oa]s?\b|\bcarissim\w*|\bsalgad[oa]\b|\bpuxad[oa]\b|\bpesad[oa]\b|
    \b(?:valor|preco|orcamento|ficou|achei|ta|esta|muito|pouco|bem|meio)\b[^.!?]{0,25}\balt[oa]\b|
    \b(?:fora|acima)\ d[oe]\b|\bnao\ cabe\b|\bmais\ (?:barat\w*|em\ conta)\b|\bmenor\ (?:valor|preco)\b|
    \bmelhor\ (?:valor|preco)\b|\b(?:abaixar|baixar|reduzir|melhorar)\b|\bpor\ (?:muito\ )?menos\b
  /x

  def self.asked?(content)
    Rules.normalize(content).match?(ASKED)
  end

  def self.objection?(content)
    Rules.normalize(content).match?(OBJECTION)
  end

  # Cheap, for the Processor to decide whether to schedule the job.
  def self.candidate?(message)
    return false unless message.message_type == 'outgoing' && !message.private? && asked?(message.content)
    return false if message.conversation.nil? || Rejection.human?(message)

    keys(message.conversation).intersect?(STAGES)
  end

  def self.keys(conversation)
    conversation.label_list.map { |label| RottaFollowUp::Future.key(label) }
  end

  def initialize(message)
    @message = message
    @conversation = message.conversation
    @account = message.account
  end

  def call
    return if @account.rotta_automatic_label_logs.exists?(event_key: event_key)

    @conversation.with_lock do
      reason = blocked_reason
      next record('skipped', 'reason' => reason) if reason

      title = @account.labels.find { |label| RottaFollowUp::Future.key(label.title) == 'kelvin' }&.title
      raise 'Etiqueta kelvin não foi encontrada nesta conta.' unless title

      @conversation.update_labels(@conversation.label_list.to_a + [title])
      # The calculator only takes a KELVIN it can see being added after the quote.
      @conversation.messages.create!(account_id: @account.id, inbox_id: @conversation.inbox_id, message_type: :activity,
                                     content: "#{AUTHOR} adicionou #{title}",
                                     content_attributes: { activity: { type: 'label_changed' } })
      record('applied', 'labels' => @conversation.label_list.to_a)
    end
  end

  private

  def blocked_reason
    @conversation.reload
    labels = self.class.keys(@conversation)
    return 'fora_da_trilha' if labels.intersect?(BLOCKING) || !labels.intersect?(STAGES)
    return 'nao_entregue' if @message.reload.status == 'failed'
    return 'conversa_seguiu' if went_on?
    return 'sem_orcamento' unless before.where(message_type: :outgoing).where('content ~* ?', QUOTE).exists?
    return 'sem_pedido_de_preco' unless @message.message_type == 'incoming' || self.class.objection?(Rejection.burst_before(@message))

    nil
  end

  # The client wrote again, a person answered or the value was already decided.
  # An answer of the assistant alone does not settle the price.
  def went_on?
    later.any? do |item|
      item.message_type == 'incoming' || Rejection.human?(item) || item.content.to_s.match?(FINAL_QUOTE) ||
        Rotta::AutomaticLabels::RejectionRules.final_offer?(item.content)
    end
  end

  def later
    @conversation.messages.where(private: false, message_type: [:incoming, :outgoing]).where.not(status: :failed)
                 .where('(messages.created_at, messages.id) > (?, ?)', @message.created_at, @message.id).reorder(:created_at, :id).limit(30)
  end

  def before
    @conversation.messages.where(private: false).where('(messages.created_at, messages.id) < (?, ?)', @message.created_at, @message.id)
  end

  def event_key
    "#{@message.id}:#{KEY}"
  end

  def record(status, metadata)
    RottaAutomaticLabelLog.create_with(
      account: @account, conversation: @conversation, message: @message, automation_key: KEY, status: status, metadata: metadata
    ).find_or_create_by!(account: @account, event_key: event_key)
  rescue ActiveRecord::RecordNotUnique
    nil
  end
end
