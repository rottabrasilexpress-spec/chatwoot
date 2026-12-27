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

  it 'takes a new total to the profile, as typed by the team' do
    money = lambda do |total|
      [{ 'id' => 'f1', 'status' => 'active', 'payments' => { 'total' => total, 'stages' => [{ 'key' => 'sinal', 'amount' => total }] },
         'docs' => { 'contract' => { 'state' => 'signed', 'envelope_id' => 'c1' } } }]
    end
    contact.update!(custom_attributes: { 'rotta_move_profile' => { 'budget_value' => 'R$ 4.000,00', 'origin' => 'Santos/SP' } })
    described_class.new(contact.reload, freights: money.call(4000), generated_at: 2.minutes.ago.iso8601).save!
    described_class.new(contact.reload, freights: money.call(4400), generated_at: Time.current.iso8601).save!

    attributes = contact.reload.custom_attributes
    expect(attributes['rotta_move_profile']).to eq('budget_value' => 'R$ 4.400,00', 'origin' => 'Santos/SP')
    expect(attributes.dig('rotta_profile_typed', 'budget_value')).to be_present
    expect(attributes.dig('rotta_payments', 'freights', 'f1', 'total_at')).to be_present
  end

  it 'ignores an old contract seen for the first time' do
    allow(Rotta::ContractClosedLabelJob).to receive(:perform_later)
    old = [{ 'id' => 'f1', 'docs' => { 'contract' => { 'state' => 'signed', 'envelope_id' => 'c1', 'sent_at' => 40.days.ago.iso8601 } } }]
    described_class.new(contact, freights: old, generated_at: Time.current.iso8601).save!

    expect(Rotta::ContractClosedLabelJob).not_to have_received(:perform_later)
  end
end
