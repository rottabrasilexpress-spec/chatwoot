require 'rails_helper'

RSpec.describe RottaHub::ClosedLabel do
  let!(:account) { create(:account) }
  let!(:inbox) { create(:inbox, account: account) }
  let!(:contact) { create(:contact, account: account, name: 'Luiza', phone_number: '+5511982377776') }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:pickup_on) { RottaPickup.today + 1 }

  before { create(:label, account: account, title: 'clientes-fechados') }

  def trail(state: 'signed', collection_date: pickup_on.iso8601, envelope_id: 'contract-1')
    contact.update!(custom_attributes: {
                      'rotta_hub' => { 'linked' => true, 'freights' => [{
                        'id' => 'f1', 'collection_date' => collection_date, 'delivery_date' => (pickup_on + 5).iso8601,
                        'docs' => { 'contract' => { 'state' => state, 'envelope_id' => envelope_id } }
                      }] }
                    })
  end

  def apply
    described_class.new(contact.reload, 'f1').apply!
  end

  it 'closes the client with the dates of the contract and ends the sales stage' do
    conversation.update_labels(%w[caio-atencao orcamento-feito])
    trail

    expect(apply).to eq('applied')
    expect(conversation.reload.label_list).to match_array(%w[caio-atencao clientes-fechados])
    expect(conversation.rotta_pickup).to have_attributes(starts_on: pickup_on, delivery_on: pickup_on + 5)
  end

  it 'waits for the signature' do
    trail(state: 'viewed')

    expect(apply).to be_nil
    expect(conversation.reload.label_list).to be_empty
  end

  it 'runs once per signature, so a label taken off by hand stays off' do
    trail
    apply
    conversation.reload.update_labels([])

    expect(apply).to be_nil
    expect(conversation.reload.label_list).to be_empty

    trail(envelope_id: 'contract-2')
    expect(apply).to eq('applied')
  end

  it 'asks for the date in the timeline when the contract has none' do
    trail(collection_date: nil)

    expect(apply).to eq('sem_data')
    expect(conversation.reload.label_list).to be_empty
    expect(conversation.messages.activity.last.content).to include('sem data de coleta')
  end
end
