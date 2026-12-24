require 'rails_helper'

RSpec.describe RottaHub::DocumentResend do
  let(:account) { create(:account) }
  let(:envelope_id) { SecureRandom.uuid }
  let(:state) { 'expired' }
  let(:contact) do
    docs = { 'inventory' => { 'state' => state, 'envelope_id' => envelope_id } }
    create(:contact, account: account, phone_number: '+5535990001550',
                     custom_attributes: { RottaHub::TrailStore::KEY => { 'freights' => [{ 'id' => 'f1', 'docs' => docs }] } })
  end
  let(:client) { instance_double(RottaHub::Client) }
  let(:resend) { described_class.new(account, contact, envelope_id, agent: 'Kelvin') }
  let(:order) { { envelope_id: envelope_id, contact_phone: '+5535990001550', agent: 'Kelvin' } }

  before { allow(RottaHub::Client).to receive(:new).and_return(client) }

  it 'checks without sending' do
    allow(client).to receive(:resend_document).and_return('ok' => true, 'people' => [{ 'role' => 'customer' }], 'deadline_at' => '2026-12-27T12:00:00Z')
    expect(resend.check).to eq('people' => [{ 'role' => 'customer' }], 'deadline_at' => '2026-12-27T12:00:00Z')
    expect(client).to have_received(:resend_document).with(**order, check: true)
  end

  it 'sends to the number of the conversation, and a slow trail does not undo it' do
    allow(client).to receive(:resend_document).and_return('envelope_id' => 'e2', 'deadline_at' => '2026-12-27T12:00:00Z')
    allow(RottaHub::Sync).to receive(:new).and_raise(RottaHub::Client::Error, 'lento')
    expect(resend.call).to eq('envelope_id' => 'e2', 'deadline_at' => '2026-12-27T12:00:00Z')
    expect(client).to have_received(:resend_document).with(**order)
  end

  context 'when it is not expired any more' do
    let(:state) { 'sent' }

    it 'refuses' do
      expect { resend.call }.to raise_error(RottaHub::Client::Error, /não está mais vencido/)
    end
  end
end
