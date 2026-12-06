# Read-only report of the Caio Atenção decision over recent client messages,
# compared with what happened (label now or applied in the window). Changes
# nothing, sends nothing. With llm: true it calls OpenRouter like production.
#
#   bundle exec rails runner 'Rotta::AutomaticLabels::CaioAudit.new(days: 3).run'
#
# Each line: verdict, conversation, phase, category or skip reason, excerpt.
#   AMBOS    flagged before and now
#   NOVO     flagged now, was not before
#   REMOVIDO flagged before, not now
#   NAO      not flagged (listed only after a quote, archived or closed)
class Rotta::AutomaticLabels::CaioAudit
  LISTED_MISS_PHASES = %w[post_quote archived closed].freeze

  def initialize(days: 3, llm: true, io: $stdout, only: nil, account_id: nil)
    @days = days
    @llm = llm
    @io = io
    @only = only
    @account_id = account_id || ENV.fetch('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').to_i
  end

  def run
    since = Time.find_zone('America/Sao_Paulo').now.beginning_of_day - (@days - 1).days
    scope = Conversation.where(account_id: @account_id).where('conversations.last_activity_at >= ?', since)
    scope = scope.where(display_id: @only) if @only
    totals = Hash.new(0)
    scope.find_each do |conversation|
      row = audit(conversation, since)
      next unless row

      totals[row[:verdict]] += 1
      @io.puts(line(row)) if row[:verdict] != 'NAO' || LISTED_MISS_PHASES.include?(row[:outcome]&.phase)
      @io.flush
    end
    @io.puts("RESUMO desde #{since.to_date} #{totals.to_h}")
  end

  private

  def audit(conversation, since)
    labels = conversation.label_list.to_a
    had_label = labels.any? { |label| canonical(label) == 'caio-atencao' }
    old_applied = RottaAutomaticLabelLog.where(conversation_id: conversation.id, status: 'applied',
                                               automation_key: %w[caio_attention budget_revision])
                                        .where('created_at >= ?', since).exists?
    judged_labels = labels.reject { |label| canonical(label) == 'caio-atencao' }
    messages = client_messages(conversation, since)
    return if messages.empty?

    hit = nil
    last = nil
    messages.each do |message|
      last = Rotta::AutomaticLabels::CaioDecision.new(message, llm: @llm, labels: judged_labels).call
      if last.skip_reason == Rotta::AutomaticLabels::CaioDecision::AUDIO_PENDING
        last = Rotta::AutomaticLabels::CaioDecision.new(message, llm: @llm, labels: judged_labels).audio_reply_outcome
      end
      next unless last.apply?

      hit = [message, last]
      break
    end

    { conversation: conversation, verdict: verdict(had_label || old_applied, hit.present?),
      message: hit&.first || messages.last, outcome: hit&.last || last, labels: judged_labels }
  rescue StandardError => e
    @io.puts("ERRO ##{conversation.display_id} #{e.class}: #{e.message.first(200)}")
    nil
  end

  def client_messages(conversation, since)
    scope = conversation.messages.where(message_type: :incoming, private: false).where('messages.created_at >= ?', since)
    archived_at = conversation.additional_attributes.to_h['rotta_archived_at']
    scope = scope.where('messages.created_at > ?', Time.zone.parse(archived_at)) if conversation.rotta_archived? && archived_at.present?
    scope.reorder(:created_at, :id).includes(attachments: { file_attachment: :blob }).to_a
  end

  def verdict(before, now)
    return 'AMBOS' if before && now
    return 'NOVO' if now
    return 'REMOVIDO' if before

    'NAO'
  end

  def line(row)
    outcome = row[:outcome]
    what = outcome.apply? ? "#{outcome.category}/#{outcome.source}" : "skip:#{outcome.skip_reason}"
    what += " conf=#{outcome.confidence.round(2)}" if outcome.confidence && outcome.source != 'regra'
    what += ' RECUPERADO' if outcome.recovered
    detail = outcome.detail.present? ? " {#{outcome.detail.to_s.gsub(/\s+/, ' ').first(90)}}" : ''
    [
      row[:verdict].ljust(8),
      "##{row[:conversation].display_id}".ljust(6),
      outcome.phase.to_s.ljust(10),
      what,
      "[#{row[:labels].join(',').first(40)}]",
      "| #{outcome.excerpt.to_s.gsub(/\s+/, ' ').first(140)}#{detail}"
    ].join(' ')
  end

  def canonical(value)
    I18n.transliterate(value.to_s).downcase.gsub(/[^a-z0-9]+/, '-').gsub(/^-|-$/, '').sub(/\A\d+-/, '')
  end
end
