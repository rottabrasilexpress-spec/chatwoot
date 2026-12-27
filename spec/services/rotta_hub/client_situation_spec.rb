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

  it 'tells what happened last first, in words without the names of the tools' do
    trail(contract: { 'state' => 'canceled' })
    ['Hub Rotta · Contrato cancelado no hub', 'Hub Rotta · Documentos arquivados por Ana para fazer de novo.',
     'Calendário · Coleta agora em 12/01/2027 (antes 10/01/2027) · a IA leu na conversa, do cliente: “pode ser dia 12”']
      .each_with_index do |content, index|
      create(:message, account: account, conversation: conversation, message_type: :activity, content: content, created_at: (3 - index).hours.ago)
    end

    lines = described_class.new(conversation.reload).text.lines.grep(/Aconteceu/)

    expect(lines[0]).to include('Coleta agora em 12/01/2027 (antes 10/01/2027)')
    expect(lines[1]).to include('A equipe está refazendo os documentos')
    expect(lines[2]).to include('Contrato cancelado')
    expect(lines.join).not_to match(/hub|arquivad|Ana|IA leu/i)
  end

  it 'says that a payment waits for the team and never who the driver is' do
    trail(contract: { 'state' => 'signed' })
    hub = contact.custom_attributes['rotta_hub'].deep_dup
    hub['freights'][0]['docs']['service_order'] = { 'state' => 'sent', 'signers' => [{ 'role' => 'driver', 'phone' => '11999990000' }] }
    review = { 'reason' => 'cliente_disse', 'message_id' => 1 }
    contact.update!(custom_attributes: { 'rotta_hub' => hub, 'rotta_payments' => {
                      'freights' => { 'f1' => { 'stages' => { 'coleta' => { 'received' => 200, 'review' => review } } } }
                    } })

    text = described_class.new(conversation.reload).text

    expect(text).to include('em aberto, já entraram R$ 200,00; há um pagamento que a equipe ainda vai conferir', 'Valor total: R$ 3.300,00')
    expect(text).to include('Motorista: já definido pela equipe')
    expect(text).not_to include('11999990000')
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
