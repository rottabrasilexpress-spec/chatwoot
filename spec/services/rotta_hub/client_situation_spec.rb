require 'rails_helper'

RSpec.describe RottaHub::ClientSituation do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account) }
  let(:conversation) { create(:conversation, account: account, contact: contact) }

  def trail(contract:, inventory: { 'state' => 'missing' })
    contact.update!(custom_attributes: { 'rotta_hub' => { 'linked' => true, 'freights' => [
                      { 'id' => 'f1', 'code' => 'RB-1', 'created_at' => '2026-12-18T10:00:00Z', 'collection_date' => '2027-01-10',
                        'payments' => { 'stages' => [{ 'key' => 'sinal', 'amount' => 1100, 'paid' => true },
                                                     { 'key' => 'coleta', 'amount' => 2200, 'paid' => false }] },
                        'docs' => { 'contract' => contract, 'inventory' => inventory } }
                    ] } })
  end

  it 'tells the assistant that the contract expired, with payments, dates and the notes of the conversation' do
    trail(contract: { 'state' => 'expired', 'sent_at' => '2026-12-19T12:00:00Z', 'deadline_at' => '2026-12-22T12:00:00Z' })
    create(:message, account: account, conversation: conversation, message_type: :activity,
                     content: 'Hub Rotta · Contrato expirou sem assinatura')
    create(:message, account: account, conversation: conversation, message_type: :activity, content: 'Caio adicionou kelvin')

    text = described_class.new(conversation.reload).text

    expect(text).to include('Contrato: expirou sem assinatura em 22/12/2026 (tinha sido enviado em 19/12/2026)')
    expect(text).to include('sinal R$ 1.100,00 (pagamento recebido); parcela da coleta R$ 2.200,00 (em aberto)')
    expect(text).to include('coleta em 10/01/2027', 'Contrato expirou sem assinatura')
    expect(text).not_to include('Inventário:', 'adicionou kelvin', 'Hub Rotta')
  end

  it 'says who still has to sign' do
    trail(contract: { 'state' => 'signed', 'done_at' => '2026-12-20T12:00:00Z' },
          inventory: { 'state' => 'partial', 'signers' => [{ 'role' => 'driver', 'status' => 'signed' }, { 'role' => 'customer', 'status' => 'pending' }] })

    text = described_class.new(conversation.reload).text

    expect(text).to include('Contrato: assinado por todos em 20/12/2026', 'Inventário: já assinado pelo motorista; falta o cliente')
  end

  it 'forgets the unsigned contract of a freight that was made again and signed' do
    trail(contract: { 'state' => 'signed', 'done_at' => '2026-12-20T12:00:00Z' })
    hub = contact.custom_attributes['rotta_hub']
    old = { 'id' => 'f0', 'code' => 'RB-0', 'created_at' => '2026-12-10T10:00:00Z', 'docs' => { 'contract' => { 'state' => 'expired' } } }
    contact.update!(custom_attributes: { 'rotta_hub' => hub.merge('freights' => [old, *hub['freights']]) })

    text = described_class.new(conversation.reload).text

    expect(text).to include('Contrato: assinado por todos')
    expect(text).not_to include('expirou', 'RB-0')
  end

  it 'has nothing to say about a client without documents' do
    expect(described_class.new(conversation).text).to eq('')
  end
end
