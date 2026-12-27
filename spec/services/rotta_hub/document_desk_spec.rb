require 'rails_helper'

RSpec.describe RottaHub::DocumentDesk do
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, name: 'Kelvin') }
  let(:freight_id) { SecureRandom.uuid }
  let(:contact) do
    create(:contact, account: account, phone_number: '+5511900000000',
                     custom_attributes: { RottaHub::TrailStore::KEY => { 'freights' => [{ 'id' => freight_id, 'docs' => {} }] } })
  end
  let(:client) { instance_double(RottaHub::Client) }
  let(:desk) { described_class.new(contact, user: user, client: client) }

  it 'asks the hub about a freight of this client' do
    allow(client).to receive(:document).and_return('review' => {})
    desk.run('review', freight_id: freight_id, document_type: 'contract')
    expect(client).to have_received(:document).with(hash_including(action: 'review', freight_id: freight_id, contact_phone: '5511900000000'))
  end

  it 'refuses the freight or the draft of somebody else' do
    expect { desk.run('review', freight_id: SecureRandom.uuid, document_type: 'contract') }.to raise_error(described_class::Error, /não encontrado/)
    expect { desk.run('read', draft_id: SecureRandom.uuid) }.to raise_error(described_class::Error, /expirou/)
  end

  it 'opens the freight it has just saved, and a slow trail does not undo it' do
    saved = SecureRandom.uuid
    allow(client).to receive(:document).and_return('freight_id' => saved)
    allow(RottaHub::Sync).to receive(:new).and_raise(RottaHub::Client::Error, 'lento')
    desk.run('save', freight_id: freight_id, document_type: 'contract', values: { name: 'Marina' })
    expect { desk.run('review', freight_id: saved, document_type: 'contract') }.not_to raise_error
  end

  it 'sends with the seal, what was accepted and who sent it' do
    allow(client).to receive(:document).and_return('envelope_id' => 'e1')
    desk.run('send', freight_id: freight_id, document_type: 'contract', seal: 's', accepted: ['x'], deadline_days: 5, copy_emails: [])
    expect(client).to have_received(:document).with(hash_including(action: 'send', seal: 's', accepted: ['x'], deadline_days: 5, agent: 'Kelvin'))
  end

  it 'takes the document chosen on the computer, and only a real picture or PDF' do
    file = { 'name' => 'rg.pdf', 'content_type' => 'text/plain', 'data' => Base64.strict_encode64('%PDF-1.7') }
    expect(RottaHub::ContractDraft.uploaded_document(file)).to have_attributes(content_type: 'application/pdf', size: 8, content: '%PDF-1.7')
    expect { RottaHub::ContractDraft.uploaded_document(file.merge('data' => Base64.strict_encode64('MZ'))) }
      .to raise_error(RottaHub::ContractDraft::Error, /não é PDF/)
  end

  it 'knows only its own operations' do
    expect { desk.run('grant!', {}) }.to raise_error(described_class::Error, /desconhecido/)
  end
end
