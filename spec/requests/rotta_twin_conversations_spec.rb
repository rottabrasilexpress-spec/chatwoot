require 'rails_helper'

RSpec.describe 'One WhatsApp conversation for each client' do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :administrator) }
  let(:headers) { agent.create_new_auth_token }
  let(:inbox) { create(:inbox, account: account, channel: create(:channel_api, account: account)) }
  let(:contact) { create(:contact, account: account, phone_number: '+5535990001550') }
  let(:url) { "/api/v1/accounts/#{account.id}/conversations" }

  before { stub_const('ENV', ENV.to_h.merge('ROTTABRASIL_CHATWOOT_ACCOUNT_ID' => account.id.to_s)) }

  def ask_for_conversation
    post url, params: { contact_id: contact.id, inbox_id: inbox.id }, headers: headers, as: :json
    response.parsed_body['id']
  end

  it 'gives back the conversation in use instead of opening another one' do
    first = ask_for_conversation
    expect(ask_for_conversation).to eq(first)
    expect(contact.conversations.count).to eq(1)
    expect(contact.contact_inboxes.count).to eq(1)
  end

  it 'still opens the first conversation of a new client' do
    expect { ask_for_conversation }.to change(Conversation, :count).by(1)
  end

  context 'with a twin that was already born' do
    let!(:original) { create(:conversation, account: account, inbox: inbox, contact: contact, created_at: 1.day.ago) }
    let!(:twin) { create(:conversation, account: account, inbox: inbox, contact: contact, created_at: 10.minutes.ago) }
    let!(:message) { create(:message, account: account, inbox: inbox, conversation: twin, message_type: :outgoing, content: 'Pra deixar a sua mudança agendada') }

    it 'takes its messages to the original and answers by both numbers' do
      expect(Rotta::TwinConversations.join_recent(account)).to eq(1)
      expect(message.reload.conversation_id).to eq(original.id)
      expect(Conversation.exists?(twin.id)).to be(false)

      get "#{url}/#{twin.display_id}/messages", headers: headers, as: :json
      expect(response).to have_http_status(:ok)
      expect(response.parsed_body['payload'].pluck('content')).to include('Pra deixar a sua mudança agendada')
    end

    it 'leaves alone a conversation somebody already works on' do
      twin.update_labels(['kelvin'])
      expect(Rotta::TwinConversations.join_recent(account)).to eq(0)
      expect(Conversation.exists?(twin.id)).to be(true)
    end
  end
end
