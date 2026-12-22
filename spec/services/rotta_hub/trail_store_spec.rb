require 'rails_helper'

RSpec.describe RottaHub::TrailStore do
  let!(:account) { create(:account) }
  let!(:inbox) { create(:inbox, account: account) }
  let!(:contact) { create(:contact, account: account, phone_number: '+5519992327840') }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }

  def freights(state)
    [{ 'id' => 'f1', 'code' => 'f1', 'created_at' => 10.days.ago.iso8601,
       'docs' => { 'inventory' => { 'state' => state, 'envelope_id' => 'inv-1', 'signers' => [] } } }]
  end

  it 'broadcasts the changes as rotta_hub.updated for the pop-up' do
    described_class.new(contact, freights: freights('sent'), generated_at: 2.minutes.ago.iso8601).save!
    allow(ActionCableBroadcastJob).to receive(:perform_later)

    described_class.new(contact.reload, freights: freights('signed'), generated_at: Time.current.iso8601).save!

    expect(ActionCableBroadcastJob).to have_received(:perform_later).with(
      ["account_#{account.id}"],
      'rotta_hub.updated',
      hash_including(contact_id: contact.id, conversation_id: conversation.display_id,
                     events: [hash_including(text: 'Inventário assinado pelo cliente e pelo motorista')])
    )
  end

  it 'closes the client when the contract is sent and again when it is signed' do
    contract = lambda do |state|
      [{ 'id' => 'f1', 'created_at' => 10.days.ago.iso8601,
         'docs' => { 'contract' => { 'state' => state, 'envelope_id' => 'contract-1' } } }]
    end
    allow(Rotta::ContractClosedLabelJob).to receive(:perform_later)
    described_class.new(contact, freights: contract.call('missing'), generated_at: 3.minutes.ago.iso8601).save!
    expect(Rotta::ContractClosedLabelJob).not_to have_received(:perform_later)

    described_class.new(contact.reload, freights: contract.call('sent'), generated_at: 2.minutes.ago.iso8601).save!
    expect(Rotta::ContractClosedLabelJob).to have_received(:perform_later).with(contact.id, 'f1').once

    described_class.new(contact.reload, freights: contract.call('signed'), generated_at: Time.current.iso8601).save!
    expect(Rotta::ContractClosedLabelJob).to have_received(:perform_later).with(contact.id, 'f1').twice
  end

  it 'ignores an old contract seen for the first time' do
    allow(Rotta::ContractClosedLabelJob).to receive(:perform_later)
    old = [{ 'id' => 'f1', 'docs' => { 'contract' => { 'state' => 'signed', 'envelope_id' => 'c1', 'sent_at' => 40.days.ago.iso8601 } } }]
    described_class.new(contact, freights: old, generated_at: Time.current.iso8601).save!

    expect(Rotta::ContractClosedLabelJob).not_to have_received(:perform_later)
  end
end
