require 'rails_helper'

RSpec.describe 'Rotta linked quotes API', type: :request do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :administrator, name: 'Caio Teste') }
  let(:inbox) { create(:inbox, account: account, channel: create(:channel_api, account: account)) }
  let(:profile) { { 'origin' => 'Santo André/SP', 'destination' => 'Curitiba/PR' } }
  let(:ana) { create(:contact, account: account, name: 'Ana Teste', phone_number: '+5511900001101', custom_attributes: { 'rotta_move_profile' => profile }) }
  let(:jose) { create(:contact, account: account, name: 'José Teste', phone_number: '+5511900007001') }
  let(:endpoint) { "/api/v1/accounts/#{account.id}/rotta/linked_quotes" }
  let(:said) do
    { from_phone: '5511900007001@s.whatsapp.net', phone: '11 90000-1101', name: 'Ana', relation: 'esposa',
      details: { origin: 'Santo André', destination: 'Curitiba', date: '' }, customer_text: '', source_message_id: '' }
  end

  before do
    allow(RottaHub::QuoteHistory).to receive(:new).and_return(instance_double(RottaHub::QuoteHistory, call: nil))
    [ana, jose].each { |contact| create(:conversation, account: account, inbox: inbox, contact: contact) }
  end

  it 'refuses who has no credential' do
    post endpoint, params: said, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'refuses a credential of another account' do
    post endpoint, params: said, headers: { api_access_token: create(:user, account: create(:account)).access_token.token }, as: :json
    expect(response).to have_http_status(:unauthorized)
  end

  it 'answers the assistant by the WhatsApp of whoever is speaking' do
    post endpoint, params: said, headers: { api_access_token: agent.access_token.token }, as: :json

    expect(response).to have_http_status(:success)
    expect(response.parsed_body).to include('status' => 'confirmed', 'person' => { 'first_name' => 'Ana' })
    expect(response.headers['Cache-Control']).to include('no-store')
  end

  it 'lets the team find, link, see and undo' do
    headers = agent.create_new_auth_token
    get "#{endpoint}/search", params: { contact_id: jose.id, q: 'ana' }, headers: headers
    expect(response.parsed_body['people'].pluck('contact_id')).to eq([ana.id])

    post "#{endpoint}/link", params: { contact_id: jose.id, other_contact_id: ana.id, quoted_id: ana.id, relation: 'esposa' }, headers: headers, as: :json
    expect(response.parsed_body['links'].first).to include('name' => 'Ana Teste', 'role' => 'quoted', 'state' => 'confirmed', 'by' => 'Caio Teste')

    get endpoint, params: { contact_id: ana.id, brief: true }, headers: headers
    expect(response.parsed_body['links'].first).to include('name' => 'José Teste', 'role' => 'came')

    post "#{endpoint}/undo", params: { contact_id: ana.id, other_contact_id: jose.id }, headers: headers, as: :json
    expect(response.parsed_body['links']).to eq([])
    expect(jose.reload.custom_attributes.dig('rotta_linked_quotes', 'links')).to be_nil
  end

  describe 'when who asked for the quote wants secrecy' do
    let(:bot) { { api_access_token: agent.access_token.token } }
    let(:mark) { { from_phone: '5511900001101@s.whatsapp.net', customer_text: 'texto', source_message_id: 'A1' } }

    it 'refuses who has no credential' do
      post "#{endpoint}/private", params: mark, as: :json
      expect(response).to have_http_status(:unauthorized)
    end

    it 'keeps it from everybody until the team takes the mark off' do
      2.times { post "#{endpoint}/private", params: mark, headers: bot, as: :json }
      expect(response.parsed_body).to eq('status' => 'ok')

      post endpoint, params: said, headers: bot, as: :json
      expect(response.parsed_body['status']).to eq('ask_team')

      post "#{endpoint}/allow", params: { contact_id: ana.id }, headers: agent.create_new_auth_token, as: :json
      post endpoint, params: said, headers: bot, as: :json
      expect(response.parsed_body['status']).to eq('confirmed')
    end

    it 'puts an old link in doubt on both sides' do
      Rotta::LinkedQuotes::Store.link!(came: jose, quoted: ana, state: 'confirmed', force: true)
      post "#{endpoint}/private", params: mark, headers: bot, as: :json
      states = [ana, jose].map { |contact| Rotta::LinkedQuotes::Store.links(contact.reload).first['state'] }
      expect(states).to eq(%w[doubt doubt])
    end
  end

  describe 'what the assistant reads before every answer' do
    let(:gaps) { "/api/v1/accounts/#{account.id}/rotta_hub/closing_gaps" }

    before { Rotta::LinkedQuotes::Store.link!(came: jose, quoted: ana, state: 'confirmed', force: true, relation: 'esposa') }

    def read
      get gaps, params: { phone: '5511900007001@s.whatsapp.net' }, headers: { api_access_token: agent.access_token.token }
      response.parsed_body
    end

    it 'tells about the linked move' do
      expect(read['text']).to include('MESMA MUDANÇA (conferido)', 'Ana (esposa)')
    end

    it 'answers as before when it fails' do
      allow(Rotta::LinkedQuotes::Moves).to receive(:new).and_raise(StandardError)
      expect(read).to include('linked' => '', 'gaps' => [])
      expect(response).to have_http_status(:success)
    end
  end

  it 'does not link a client to itself' do
    post "#{endpoint}/link", params: { contact_id: ana.id, other_contact_id: ana.id }, headers: agent.create_new_auth_token, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end
end
