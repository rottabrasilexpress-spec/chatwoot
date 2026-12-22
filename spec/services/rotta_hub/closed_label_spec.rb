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

  it 'closes the client with the dates of the contract and keeps only Caio Atenção' do
    conversation.update_labels(%w[caio-atencao orcamento-feito kelvin])
    trail

    expect(apply).to eq('applied')
    expect(conversation.reload.label_list).to match_array(%w[caio-atencao clientes-fechados])
    expect(conversation.rotta_pickup).to have_attributes(starts_on: pickup_on, delivery_on: pickup_on + 5)
  end

  it 'closes as soon as the contract is sent and tells the dashboards what changed' do
    conversation.update_labels(%w[orcamento-feito])
    trail(state: 'sent')
    allow(ActionCableBroadcastJob).to receive(:perform_later)

    expect(apply).to eq('applied')
    expect(conversation.reload.label_list).to eq(%w[clientes-fechados])
    expect(ActionCableBroadcastJob).to have_received(:perform_later).with(
      ["account_#{account.id}"], 'rotta_hub.labels_updated',
      hash_including(conversation_id: conversation.display_id, reason: 'sent', added: %w[clientes-fechados], removed: %w[orcamento-feito])
    )
  end

  it 'leaves an expired or canceled contract alone' do
    conversation.update_labels(%w[orcamento-feito])
    trail(state: 'expired')

    expect(apply).to be_nil
    expect(conversation.reload.label_list).to eq(%w[orcamento-feito])
  end

  describe '.for_draft' do
    def open_contract(move_date)
      contact.update!(custom_attributes: { 'rotta_move_profile' => { 'move_date' => move_date } })
      described_class.for_draft(conversation.reload, key: SecureRandom.uuid).tap { |labels| @status = labels.apply! }
    end

    it 'closes with the exact day of the profile and lets the contract correct it' do
      conversation.update_labels(%w[orcamento-feito])
      expect(open_contract(pickup_on.strftime('%d/%m')).changes).to include(added: %w[clientes-fechados], removed: %w[orcamento-feito])
      expect(@status).to eq('applied')
      expect(conversation.reload.rotta_pickup.starts_on).to eq(pickup_on)

      trail(state: 'sent', collection_date: (pickup_on + 2).iso8601)
      expect(apply).to eq('ja_fechado')
      expect(conversation.reload.rotta_pickup.starts_on).to eq(pickup_on + 2)
    end

    it 'waits for the contract to be sent when there is no exact day' do
      conversation.update_labels(%w[orcamento-feito])
      open_contract('A combinar')

      expect(@status).to eq('sem_data')
      expect(conversation.reload.label_list).to eq(%w[orcamento-feito])
    end
  end

  it 'runs once per contract, so a label taken off by hand stays off' do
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
