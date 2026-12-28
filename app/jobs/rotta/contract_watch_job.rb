# Clients who sent everything for the contract, have no contract and whose day
# is close: Caio is called before the client has to ask (28/12/2026).
class Rotta::ContractWatchJob < ApplicationJob
  queue_as :scheduled_jobs

  KEY = 'caio_contract_watch'.freeze
  DAYS_AHEAD = 3
  STAGES_OUT = %w[arquivado arquivados clientes-fechados finalizados].freeze

  def perform
    account = Account.find_by(id: ENV.fetch('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').to_i)
    return unless account && Rotta::AutomaticLabels::Settings.for(account)['caio_attention']

    candidates(account).find_each { |conversation| look(conversation) }
  end

  private

  def candidates(account)
    said = account.messages.where(message_type: :outgoing).where('messages.created_at > ?', RottaHub::ContractState::WINDOW.ago)
                  .where('messages.content ~* ?', RottaHub::ContractState::REGISTERED)
    account.conversations.where(id: said.select(:conversation_id)).includes(:contact)
  end

  def look(conversation)
    return if conversation.label_list.any? { |label| STAGES_OUT.include?(Rotta::PersonNeeded.canonical(label)) }

    state = RottaHub::ContractState.new(conversation)
    today = Time.current.in_time_zone(RottaPickup::TIME_ZONE).to_date
    day = state.wanted_day(today)
    return unless day&.between?(today, today + DAYS_AHEAD) && state.waiting?

    message = conversation.messages.where(message_type: :incoming, private: false).reorder(id: :desc).first
    # Once for each conversation: call_caio writes the log with this key.
    return if message.nil? || RottaAutomaticLabelLog.exists?(conversation_id: conversation.id, automation_key: KEY)

    outcome = Rotta::AutomaticLabels::CaioDecision.no_contract(state, message)
    Rotta::AutomaticLabels::Processor.new(message).call_caio(outcome, KEY)
  rescue StandardError => e
    Rails.logger.error("[Rotta::ContractWatchJob] conversation=#{conversation.id} error=#{e.class}")
  end
end
