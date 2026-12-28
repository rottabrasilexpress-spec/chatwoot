require 'rails_helper'

RSpec.describe RottaHub::ContractLock do
  subject(:lock) { described_class.new(conversation, state: state) }

  let(:conversation) { create(:conversation) }
  let(:state) { instance_double(RottaHub::ContractState, made?: made, waiting?: waiting) }
  let(:made) { false }
  let(:waiting) { true }

  before { allow(lock).to receive(:call_caio) }

  it 'takes back a pickup that has no contract and calls Caio' do
    fixed = lock.fix('Boa tarde! A coleta está prevista para amanhã, dia 29.')
    expect(fixed).to eq("Boa tarde! #{described_class::WAITING_TEXT}")
    expect(lock).to have_received(:call_caio)
  end

  it 'leaves the honest sentences alone' do
    expect(lock.fix('Sua coleta ainda não está confirmada. A data só fica reservada depois do contrato assinado.')).to be_nil
  end

  context 'when the contract was made' do
    let(:made) { true }

    it { expect(lock.fix('Sua coleta está confirmada para o dia 29.')).to be_nil }
  end

  context 'when the client did not send the data yet' do
    let(:waiting) { false }

    it { expect(lock.fix('Entendi, data 20/12 confirmada.')).to eq('Entendi, data 20/12 anotada.') }
  end
end
