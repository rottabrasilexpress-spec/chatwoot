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

  # 24/12: 48 corrections read one by one; in these the answer was right.
  context 'when the client changed something after the quoted message' do
    def item(topic, draft, said, why = '')
      { 'topic' => topic, 'draft' => draft, 'said' => said, 'message_id' => 7, 'why' => why }
    end

    def left(item, sender: 'cliente', customer_text: nil, later: [])
      messages = [{ id: 7, sender: sender, created_at: '2026-12-22T10:00:00Z', content: item['said'] }]
      later.each_with_index { |text, i| messages << { id: 8 + i, sender: 'cliente', created_at: '2026-12-23T10:00:00Z', content: text } }
      described_class.new(nil, item['draft'], revise: true, customer_text: customer_text).send(:verified, [item], messages).any?
    end

    it 'keeps the newest value, date or payment the client gave' do
      ceiling = item('Valor', 'seu teto fica em R$ 8.500', 'consigo uns 6.000')
      expect(left(ceiling, customer_text: 'vou correr atrás de mais uns 2,5 pra ficar 8 mil e meio')).to be(false)
      dates = item('Data', 'coleta entre 19 e 20/01', 'entre 27 e 30/12')
      expect(left(dates, sender: 'equipe', later: ['agora só consigo 19 ou 20/01'])).to be(false)
      expect(left(dates, sender: 'equipe', later: ['ok, obrigada'])).to be(true)
    end

    it 'lets Isabela ask for days around the date, unless the client said the day stays' do
      expect(left(item('Data', 'você teria flexibilidade de 02 a 06/01?', 'coleta dia 04/01'))).to be(false)
      expect(left(item('Data', 'com a janela do dia 02 ao 06', 'o dia fica esse mesmo dia 04/01'))).to be(true)
    end

    it 'never says the company packs and answers about a service just asked' do
      expect(left(item('Serviço', 'Nessa parte a gente não embala', 'quero que vocês embalem'))).to be(false)
      assembly = item('Serviço', 'fazemos a montagem sim, entra à parte', '🪛 *Montagem:* ❌ NÃO')
      expect(left(assembly, sender: 'equipe', customer_text: 'vocês fazem montagem também?')).to be(false)
      expect(left(assembly, sender: 'equipe', customer_text: 'qual o prazo?')).to be(true)
    end

    it 'drops a conflict the AI itself says does not exist' do
      expect(left(item('Data', 'dia 10/01', 'dia 10/01', 'Não há conflito, só confirma a data.'))).to be(false)
    end

    it 'refuses a correction that promises more than the draft' do
      check = described_class.new(nil, 'coleta dia 04/01, com janela de 02 a 06. A gente não embala.', revise: true)
      expect(check.send(:new_promise?, 'a coleta fica confirmada no dia 04/01')).to be(true)
      expect(check.send(:new_promise?, 'você quer que a gente embale, certo?')).to be(true)
      expect(check.send(:new_promise?, 'o endereço de coleta já está certo aqui')).to be(false)
    end
  end
end
