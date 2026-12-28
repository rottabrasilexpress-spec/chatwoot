# Somebody archived a client who is waiting for the contract: the conversation
# says so, for who archived to see it.
class Rotta::ArchivedWithoutContractJob < ApplicationJob
  queue_as :low

  def perform(conversation_id)
    conversation = Conversation.find_by(id: conversation_id)
    return unless conversation&.rotta_archived?

    state = RottaHub::ContractState.new(conversation)
    return unless state.waiting?

    day = state.wanted_day
    conversation.messages.create!(
      account_id: conversation.account_id, inbox_id: conversation.inbox_id, message_type: :activity,
      content: '⚠️ Arquivado sem contrato · o cliente já mandou os dados e acha que está fechado' \
               "#{day ? ". Ele espera a coleta em #{day.strftime('%d/%m')}" : ''}. Avise o cliente ou faça o contrato"
    )
  end
end
