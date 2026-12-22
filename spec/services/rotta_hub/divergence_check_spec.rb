require 'rails_helper'

# Real cases of 18 to 22/12/2026, without names. The AI answer is stubbed: what
# is tested is which conflicts pass (RottaHub::DivergenceCheck#verified).
RSpec.describe RottaHub::DivergenceCheck do
  def kept?(draft, said, revise: true, mode: :message)
    messages = [{ id: 7, sender: 'equipe', created_at: '2026-12-22', content: said }]
    item = { 'topic' => 'Serviço', 'draft' => draft, 'said' => said, 'message_id' => 7 }
    described_class.new(nil, draft, revise: revise, mode: mode).send(:verified, [item], messages).any?
  end

  let(:no_service) { '🪛 *Desmontagem:* ❌ NÃO' }

  it 'lets the tip about furniture already taken apart go to the client' do
    expect(kept?('o ideal é o guarda-roupa, a cama e as estantes irem desmontados', no_service)).to be(false)
    expect(kept?('o ideal é deixar a mesa de jantar e os armários já desmontados', 'Desmontagem: ❌ NÃO')).to be(false)
    expect(kept?('o ideal é a cama ir desmontada', 'como a desmontagem não está no seu orçamento')).to be(false)
  end

  it 'still stops a service the budget does not have' do
    expect(kept?('Fazemos sim, desmontagem e montagem.', no_service)).to be(true)
    expect(kept?('o guarda-roupa será desmontado no dia da coleta', no_service)).to be(true)
    expect(kept?('uma dica: os armários vão ser desmontados pela nossa equipe', no_service)).to be(true)
  end

  it 'still stops a tip the client already answered' do
    expect(kept?('o ideal é deixar os guarda-roupas desmontados', 'Armário pequeno com vidro na frente, não precisa desmontar')).to be(true)
  end

  it 'does not warn the team when a pending parcel is marked as paid' do
    pending_board = '*2º Na Coleta (40%):* R$ 2.200,00 - ⏳ *PENDENTE (AGUARDANDO PAGAMENTO)*'
    expect(kept?('*2º Na Coleta (40%):* R$ 2.200,00 - ⏳ PAGO', pending_board, revise: false)).to be(false)
    expect(kept?('*2º Na Coleta (40%):* R$ 2.000,00 - ⏳ PAGO', pending_board, revise: false)).to be(true)
    expect(kept?('Confirmamos o recebimento da coleta', pending_board, revise: true)).to be(true)
  end
end
