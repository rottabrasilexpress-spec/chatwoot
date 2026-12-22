require 'rails_helper'

RSpec.describe 'Api::V1::Accounts::Captain::ConversationAi', type: :request do
  let(:account) { create(:account) }
  let(:admin) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:base) { "/api/v1/accounts/#{account.id}/captain/conversation_ai" }
  let(:profile_endpoint) { "#{base}/profile" }

  describe 'cards waiting for approval' do
    let(:thread) { create(:captain_copilot_thread, account: account, user: admin, private_conversation: conversation) }
    let(:answer) do
      thread.copilot_messages.create!(
        message_type: :assistant,
        message: { content: 'Preparei.', actions: [{ id: 'a1', type: 'nota', title: 'Criar nota interna', state: 'pending', params: { text: 'Nota' } }] }
      )
    end

    def decide(user, decision)
      post "#{base}/decide", params: { message_id: answer.id, action_id: 'a1', decision: decision },
                             headers: user.create_new_auth_token, as: :json
    end

    it 'does the action only when it is approved' do
      answer
      expect(conversation.messages.where(private: true)).to be_empty

      decide(admin, 'approve')

      expect(response).to have_http_status(:success)
      expect(conversation.messages.where(private: true).sole.content).to eq('Nota')
      expect(answer.reload.message['actions'].sole).to include('state' => 'done')
    end

    it 'does nothing when it is rejected' do
      decide(admin, 'reject')

      expect(conversation.messages.where(private: true)).to be_empty
      expect(answer.reload.message['actions'].sole).to include('state' => 'rejected')
    end

    it 'does not accept a decision from someone else' do
      decide(create(:user, account: account, role: :administrator), 'approve')

      expect(response).to have_http_status(:not_found)
      expect(conversation.messages.where(private: true)).to be_empty
    end
  end

  it 'keeps what the team teaches and forgets when asked' do
    post "#{base}/memories", params: { kind: 'regra', title: 'Resumos', body: 'Começar pelo que falta.' },
                             headers: admin.create_new_auth_token, as: :json
    expect(response).to have_http_status(:success)
    rule = response.parsed_body['items'].sole
    expect(rule).to include('title' => 'Resumos')

    delete "#{base}/memories/#{rule['id']}", headers: admin.create_new_auth_token, as: :json
    expect(response.parsed_body['items']).to be_empty
  end

  it 'fills the move profile from the current conversation and persists only evidenced values' do
    message = conversation.messages.create!(
      account: account,
      inbox: conversation.inbox,
      sender: conversation.contact,
      message_type: :incoming,
      content: 'Meu nome é Luciana. A mudança será de Brasília para Salvador em 25/10/2026.'
    )
    response_body = {
      'contact_name' => 'Luciana',
      'profile' => {
        'origin' => 'Brasília',
        'destination' => 'Salvador',
        'move_date' => '25/10/2026',
        'budget_value' => nil,
        'items' => nil,
        'observations' => nil,
        'helpers_origin' => nil,
        'helpers_destination' => nil,
        'assembly_items' => nil,
        'disassembly_items' => nil
      },
      'evidence' => {
        'contact_name' => { 'message_id' => message.id, 'quote' => 'Meu nome é Luciana' },
        'origin' => { 'message_id' => message.id, 'quote' => 'de Brasília' },
        'destination' => { 'message_id' => message.id, 'quote' => 'para Salvador' },
        'move_date' => { 'message_id' => message.id, 'quote' => '25/10/2026' }
      }
    }
    client = instance_double(GlobalAiAssistant::OpenRouterClient)
    allow(GlobalAiAssistant::ProviderConfig).to receive(:api_key).and_return('test-key')
    allow(GlobalAiAssistant::OpenRouterClient).to receive(:new).and_return(client)
    allow(client).to receive(:call).and_return(response_body.to_json)

    post profile_endpoint,
         params: { conversation_id: conversation.display_id },
         headers: admin.create_new_auth_token,
         as: :json

    expect(response).to have_http_status(:success)
    expect(conversation.contact.reload.name).to eq('Luciana')
    expect(conversation.contact.custom_attributes['rotta_move_profile']).to include(
      'origin' => 'Brasília',
      'destination' => 'Salvador',
      'move_date' => '25/10/2026'
    )
    expect(JSON.parse(response.body)).to include('ok' => true, 'changed_fields' => include('origin', 'destination'))
  end

  it 'does not replace an existing profile value when the model evidence is not in the conversation' do
    conversation.contact.update!(custom_attributes: {
      'rotta_move_profile' => { 'origin' => 'São Paulo' }
    })
    message = conversation.messages.create!(
      account: account,
      inbox: conversation.inbox,
      sender: conversation.contact,
      message_type: :incoming,
      content: 'Ainda estou verificando a data da mudança.'
    )
    client = instance_double(GlobalAiAssistant::OpenRouterClient)
    allow(GlobalAiAssistant::ProviderConfig).to receive(:api_key).and_return('test-key')
    allow(GlobalAiAssistant::OpenRouterClient).to receive(:new).and_return(client)
    allow(client).to receive(:call).and_return({
      'contact_name' => nil,
      'profile' => { 'origin' => 'Rio de Janeiro' },
      'evidence' => { 'origin' => { 'message_id' => message.id, 'quote' => 'Rio de Janeiro' } }
    }.to_json)

    post profile_endpoint,
         params: { conversation_id: conversation.display_id },
         headers: admin.create_new_auth_token,
         as: :json

    expect(response).to have_http_status(:success)
    expect(conversation.contact.reload.custom_attributes['rotta_move_profile']['origin']).to eq('São Paulo')
    expect(JSON.parse(response.body)).to include('changed_fields' => [])
  end

  it 'retries once when the model returns an empty JSON response' do
    message = conversation.messages.create!(
      account: account,
      inbox: conversation.inbox,
      sender: conversation.contact,
      message_type: :incoming,
      content: 'A mudança será de Campinas para Santos.'
    )
    valid_response = {
      'contact_name' => nil,
      'profile' => { 'origin' => 'Campinas', 'destination' => 'Santos' },
      'evidence' => {
        'origin' => { 'message_id' => message.id, 'quote' => 'de Campinas' },
        'destination' => { 'message_id' => message.id, 'quote' => 'para Santos' }
      }
    }.to_json
    client = instance_double(GlobalAiAssistant::OpenRouterClient)
    allow(GlobalAiAssistant::ProviderConfig).to receive(:api_key).and_return('test-key')
    allow(GlobalAiAssistant::OpenRouterClient).to receive(:new).and_return(client)
    allow(client).to receive(:call).and_return('', valid_response)

    post profile_endpoint,
         params: { conversation_id: conversation.display_id },
         headers: admin.create_new_auth_token,
         as: :json

    expect(response).to have_http_status(:success)
    expect(JSON.parse(response.body)).to include('changed_fields' => include('origin', 'destination'))
  end

  it 'recovers explicit inventory, budget and service markers from a structured quote' do
    message = conversation.messages.create!(
      account: account,
      inbox: conversation.inbox,
      sender: conversation.contact,
      message_type: :incoming,
      content: <<~TEXT
        ORÇAMENTO FINAL
        **ORIGEM:** Patos, PB, Brasil
        **DESTINO:** Aracruz, ES, Brasil
        **COLETA:** 30/10/2026
        👷 AJUDANTES: ✅ Incluso | TOTAL: [6] | ORIGEM: [3] | DESTINO: [3]
        • [01] Geladeira
        • [02] Espelhos
        • [03] Caixas
        Valor: ✅ R$ 3.655,37
        Carga (origem): Por conta do cliente
        Descarga (destino): Por conta do cliente
        🪛 *DESMONTAGEM:* ❌ NÃO
        🪛 *MONTAGEM:* ❌ NÃO
      TEXT
    )
    empty_profile = {
      'contact_name' => nil,
      'profile' => ConversationAi::ProfileService::PROFILE_FIELDS.index_with { nil },
      'evidence' => {}
    }
    client = instance_double(GlobalAiAssistant::OpenRouterClient)
    allow(GlobalAiAssistant::ProviderConfig).to receive(:api_key).and_return('test-key')
    allow(GlobalAiAssistant::OpenRouterClient).to receive(:new).and_return(client)
    expect(client).not_to receive(:call)

    post profile_endpoint,
         params: { conversation_id: conversation.display_id },
         headers: admin.create_new_auth_token,
         as: :json

    expect(response).to have_http_status(:success)
    profile = conversation.contact.reload.custom_attributes['rotta_move_profile']
    expect(profile).to include(
      'origin' => 'Patos, PB, Brasil',
      'destination' => 'Aracruz, ES, Brasil',
      'move_date' => '30/10/2026',
      'budget_value' => 'R$ 3.655,37',
      'helpers_origin' => 0,
      'helpers_destination' => 0,
      'assembly_items' => '❌ NÃO',
      'disassembly_items' => '❌ NÃO'
    )
    expect(profile['items']).to include('Geladeira', 'Espelhos', 'Caixas')
    expect(profile['items']).not_to include('ORIGEM', 'DESTINO')
    expect(JSON.parse(response.body)['changed_fields']).to include(
      'origin', 'destination', 'move_date', 'budget_value', 'items',
      'helpers_origin', 'helpers_destination', 'assembly_items', 'disassembly_items'
    )
  end

  it 'recovers explicit routes when profile AI is unavailable' do
    conversation.messages.create!(
      account: account, inbox: conversation.inbox, sender: conversation.contact, message_type: :incoming,
      content: "Endereço de Origem: Arraial do Cabo-RJ\nEndereço de Destino: Altos-PI"
    )
    allow(GlobalAiAssistant::ProviderConfig).to receive(:api_key).and_return('test-key')
    client = instance_double(GlobalAiAssistant::OpenRouterClient)
    allow(GlobalAiAssistant::OpenRouterClient).to receive(:new).and_return(client)
    allow(client).to receive(:call).and_raise(RuntimeError, 'OpenRouter respondeu HTTP 502')

    post profile_endpoint, params: { conversation_id: conversation.display_id },
         headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('partial' => true, 'changed_fields' => contain_exactly('origin', 'destination'))
    expect(conversation.contact.reload.custom_attributes['rotta_move_profile']).to include(
      'origin' => 'Arraial do Cabo-RJ', 'destination' => 'Altos-PI'
    )
  end

  it 'fills only the route from explicit text when the agenda requests it' do
    conversation.messages.create!(
      account: account, inbox: conversation.inbox, sender: conversation.contact, message_type: :incoming,
      content: "Origem: Arraial do Cabo-RJ\nDestino: Altos-PI\nValor: R$ 1.234,00"
    )
    expect(GlobalAiAssistant::OpenRouterClient).not_to receive(:new)

    post profile_endpoint, params: { conversation_id: conversation.display_id, route_only: true },
         headers: admin.create_new_auth_token, as: :json

    expect(response).to have_http_status(:ok)
    expect(response.parsed_body).to include('partial' => false, 'changed_fields' => contain_exactly('origin', 'destination'))
    expect(conversation.contact.reload.custom_attributes['rotta_move_profile']).not_to have_key('budget_value')
  end

  it 'returns a controlled gateway timeout when the profile provider is slow' do
    allow(ConversationAi::ProfileService).to receive(:new).and_raise(
      GlobalAiAssistant::OpenRouterClient::TimeoutError
    )

    post profile_endpoint,
         params: { conversation_id: conversation.display_id },
         headers: admin.create_new_auth_token,
         as: :json

    expect(response).to have_http_status(:gateway_timeout)
    expect(JSON.parse(response.body)).to include(
      'ok' => false,
      'error' => 'A leitura da conversa demorou mais que o limite seguro.'
    )
  end
end
