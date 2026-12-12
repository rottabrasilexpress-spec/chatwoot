require 'rails_helper'

RSpec.describe Rotta::ClosedRouteJob do
  let(:account) { create(:account) }
  let(:profile) { {} }
  let(:contact) { create(:contact, account: account, custom_attributes: { 'rotta_move_profile' => profile }) }
  let(:conversation) { create(:conversation, account: account, contact: contact) }

  before do
    allow(GlobalAiAssistant::ProviderConfig).to receive(:api_key).and_return(nil)
    allow_any_instance_of(Conversation).to receive(:label_list).and_return(['clientes-fechados']) # rubocop:disable RSpec/AnyInstance
    create(:message, conversation: conversation, account: account, content: "Origem: Penha/SC\nDestino: Uibaí/BA")
  end

  it 'fills the route from the conversation' do
    described_class.perform_now(conversation.id)

    expect(contact.reload.custom_attributes['rotta_move_profile']).to include('origin' => 'Penha/SC', 'destination' => 'Uibaí/BA')
  end

  context 'when the team already typed the origin' do
    let(:profile) { { 'origin' => 'Joinville/SC' } }

    it 'only fills the destination' do
      described_class.perform_now(conversation.id)

      expect(contact.reload.custom_attributes['rotta_move_profile']).to include('origin' => 'Joinville/SC', 'destination' => 'Uibaí/BA')
    end
  end

  it 'ignores a conversation without the label' do
    allow_any_instance_of(Conversation).to receive(:label_list).and_return([]) # rubocop:disable RSpec/AnyInstance
    expect(ConversationAi::ProfileService).not_to receive(:new)

    described_class.perform_now(conversation.id)
  end
end
