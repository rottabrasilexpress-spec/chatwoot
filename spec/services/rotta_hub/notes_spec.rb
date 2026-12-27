require 'rails_helper'

RSpec.describe RottaHub::Notes do
  let!(:account) { create(:account) }
  let!(:inbox) { create(:inbox, account: account) }
  let!(:contact) { create(:contact, account: account, phone_number: '+5519992327840') }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }

  def trail(inventory)
    {
      'linked' => true,
      'freights' => [{
        'id' => 'c3a59a6e', 'code' => 'c3a59a6e', 'created_at' => 10.days.ago.iso8601,
        'docs' => { 'contract' => { 'state' => 'signed', 'envelope_id' => 'contract-1' }, 'inventory' => inventory }
      }]
    }
  end

  it 'logs the send when the document reaches the chat already viewed' do
    events = described_class.new(contact, trail({ 'state' => 'missing' }),
                                 trail({ 'state' => 'viewed', 'envelope_id' => 'inv-1' })).create!

    expect(events.map { |event| event[:text] }).to eq(['Inventário enviado para assinatura'])
    expect(conversation.messages.activity.last.content).to eq('Hub Rotta · Inventário enviado para assinatura')
  end

  it 'logs a cancellation and returns it for the pop-up' do
    events = described_class.new(contact, trail({ 'state' => 'sent', 'envelope_id' => 'inv-1' }),
                                 trail({ 'state' => 'canceled', 'envelope_id' => 'inv-1' })).create!

    expect(events.first[:text]).to eq('Inventário cancelado')
    expect(events.first[:meta]).to include('state' => 'canceled', 'doc' => 'inventory')
  end

  it 'keeps who is missing and until when for the card of the timeline, without phones' do
    signers = [{ 'role' => 'customer', 'status' => 'signed', 'signed_at' => '2026-12-20T12:00:00Z', 'phone' => '11988880000' },
               { 'role' => 'driver', 'status' => 'waiting', 'phone' => '11999990000' }]
    events = described_class.new(contact, trail({ 'state' => 'sent', 'envelope_id' => 'inv-1' }),
                                 trail({ 'state' => 'partial', 'envelope_id' => 'inv-1', 'deadline_at' => '2026-12-25T12:00:00Z',
                                         'signers' => signers })).create!

    expect(events.first[:meta]).to include('envelope_id' => 'inv-1', 'deadline_at' => '2026-12-25T12:00:00Z')
    expect(events.first[:meta]['signers']).to eq(signers.map { |signer| signer.except('phone') })
  end

  it 'does not repeat the send when the same envelope goes from sent to viewed' do
    events = described_class.new(contact, trail({ 'state' => 'sent', 'envelope_id' => 'inv-1' }),
                                 trail({ 'state' => 'viewed', 'envelope_id' => 'inv-1' })).create!

    expect(events).to eq([])
  end
end
