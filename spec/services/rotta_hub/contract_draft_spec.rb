require 'rails_helper'

RSpec.describe RottaHub::ContractDraft do
  let(:account) { create(:account) }
  let(:contact) do
    create(:contact, account: account, phone_number: '+5519992327840',
                     custom_attributes: { 'rotta_move_profile' => {
                       'origin' => 'Rua das Flores, 120, Campinas', 'destination' => 'Sorocaba',
                       'items' => "• [1] Sofá\n• [2] Cama", 'budget_value' => 'R$ 4.574,53',
                       'move_date' => '18/12', 'assembly_items' => 'Cama'
                     } })
  end
  let(:conversation) { create(:conversation, account: account, contact: contact) }
  let(:message) { create(:message, conversation: conversation, account: account, message_type: :incoming) }
  let(:client) { instance_double(RottaHub::Client) }
  let(:connection) { instance_double(Faraday::Connection) }

  before do
    allow(RottaHub::Client).to receive(:base_url).and_return('https://hub.test')
    allow(ConversationAi::ProfileService).to receive(:new).and_raise(StandardError) if defined?(ConversationAi::ProfileService)
  end

  def attach(name, type)
    attachment = message.attachments.new(account_id: account.id, file_type: type.start_with?('image') ? :image : :file)
    attachment.file.attach(io: StringIO.new('bytes'), filename: name, content_type: type)
    attachment.save!
  end

  it 'opens a contract draft with the chat data and uploads the document' do
    attach('cnh.jpg', 'image/jpeg')
    allow(client).to receive(:create_draft).and_return('id' => 'd1', 'uploads' => [{ 'signed_url' => 'https://up/1' }])
    allow(connection).to receive(:put).and_return(instance_double(Faraday::Response, success?: true))

    url = described_class.new(conversation: conversation, message: message.reload, user: nil, client: client, connection: connection).call

    expect(url).to eq('https://hub.test/?draft=d1')
    expect(client).to have_received(:create_draft).with(hash_including(
      kind: 'contract', origin_address: 'Rua das Flores, 120, Campinas', destination_address: nil,
      freight_value: 'R$ 4.574,53', helpers_origin: 0, helpers_destination: 0, chat_move_date: '18/12',
      files: [hash_including(content_type: 'image/jpeg')]
    ))
    expect(connection).to have_received(:put).with('https://up/1', 'bytes', hash_including('Content-Type' => 'image/jpeg'))
  end

  it 'refuses a message without an image or PDF' do
    attach('audio.ogg', 'audio/ogg')
    expect do
      described_class.new(conversation: conversation, message: message.reload, user: nil, client: client, connection: connection).call
    end.to raise_error(described_class::Error)
  end

  it 'reads a PDF sent as a generic binary by its extension' do
    expect(described_class.content_type_for('application/octet-stream', 'CNH.PDF')).to eq('application/pdf')
    expect(described_class.content_type_for('image/heic', 'a.heic')).to be_nil
  end

  it 'keeps a Brasília address without street name or CEP (caso Vander)' do
    profile = contact.custom_attributes['rotta_move_profile'].merge(
      'origin' => 'SQNW 305, Bloco A, Apto 113, Cond. Reserva Capital, Brasília/DF', 'destination' => 'Sexta 25'
    )
    contact.update!(custom_attributes: contact.custom_attributes.merge('rotta_move_profile' => profile))
    attach('cnh.jpg', 'image/jpeg')
    allow(client).to receive(:create_draft).and_return('id' => 'd2', 'uploads' => [{ 'signed_url' => 'https://up/1' }])
    allow(connection).to receive(:put).and_return(instance_double(Faraday::Response, success?: true))

    described_class.new(conversation: conversation, message: message.reload, user: nil, client: client, connection: connection).call

    expect(client).to have_received(:create_draft).with(hash_including(
      origin_address: 'SQNW 305, Bloco A, Apto 113, Cond. Reserva Capital, Brasília/DF', destination_address: nil
    ))
  end
end
