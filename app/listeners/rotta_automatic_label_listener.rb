class RottaAutomaticLabelListener < BaseListener
  def conversation_updated(event)
    conversation = event.data[:conversation]
    fill_closed_route(conversation, event.data[:changed_attributes])
    notify_person(conversation, event.data[:changed_attributes])
    return unless defined?(ConversationAiBrief) && conversation && ConversationAiBrief.enabled_for?(conversation.account_id)
    return unless ConversationAiBrief.recipient_id

    changes = event.data[:changed_attributes]
    return unless changes

    previous, current = changes['label_list'] || changes[:label_list]
    return unless previous.is_a?(Array) && current.is_a?(Array)

    previous_targets = ConversationAiBrief.target_labels(previous)
    current_targets = ConversationAiBrief.target_labels(current)
    return if previous_targets == current_targets

    delay = (current_targets - previous_targets).empty? ? 0 : 8.seconds
    ConversationAi::AutomaticBriefJob.set(wait: delay).perform_later(
      conversation.id, event.timestamp.utc.iso8601(6), previous.map { |label| label.to_s.parameterize }, current_targets
    )
  rescue StandardError => e
    Rails.logger.warn("[ConversationAi::AutomaticBrief] label event error=#{e.class}")
  end

  def message_created(event)
    message = event.data[:message]
    return unless message&.account_id

    Rotta::AutomaticLabelsJob.perform_later(message.id)
    refresh_closed_address(message)
    Rotta::LinkedQuotes::Handoff.schedule(message)
    Rotta::AutoProfileJob.schedule(message)
    Rotta::ClientPaperJob.schedule(message)
    Rotta::ContractPrecheckJob.schedule(message)
    Rotta::PaymentWatchJob.schedule(message)
    Rotta::DateWatchJob.schedule(message)
    notify_phones(message)
  end

  private

  # The last of the line and on its own: a failure here never stops the rest.
  def notify_phones(message)
    Rotta::PhonePush.schedule(message)
  rescue StandardError => e
    Rails.logger.warn("[Rotta::PhonePush] message event error=#{e.class}")
  end

  def notify_person(conversation, changes)
    previous, current = changes && (changes['label_list'] || changes[:label_list])
    return unless conversation && previous.is_a?(Array) && current.is_a?(Array)

    Rotta::PhonePush.schedule_person(conversation, previous, current)
  rescue StandardError => e
    Rails.logger.warn("[Rotta::PhonePush] label event error=#{e.class}")
  end

  # A closed client who sends a new address (street and number, a CEP, or the
  # word "endereço") gets the profile read again a little later, after any
  # follow-up messages, so the contract always takes the latest address.
  def refresh_closed_address(message)
    return unless message.incoming? && defined?(ConversationAi::ProfileService)

    content = message.content.to_s
    return unless ConversationAi::ProfileService.full_address?(content) || content.match?(/endere[cç]o/i)

    conversation = message.conversation
    return unless conversation&.label_list&.include?(Rotta::ClosedRouteJob::LABEL)

    Rotta::ClosedRouteJob.set(wait: 2.minutes).perform_later(conversation.id, true)
  rescue StandardError => e
    Rails.logger.warn("[Rotta::ClosedRoute] message event error=#{e.class}")
  end

  def fill_closed_route(conversation, changes)
    return unless conversation&.account_id == ENV.fetch('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').to_i

    previous, current = changes && (changes['label_list'] || changes[:label_list])
    return unless previous.is_a?(Array) && current.is_a?(Array)

    Rotta::ClosedRouteJob.perform_later(conversation.id) if (current - previous).include?(Rotta::ClosedRouteJob::LABEL)
  rescue StandardError => e
    Rails.logger.warn("[Rotta::ClosedRoute] label event error=#{e.class}")
  end
end
