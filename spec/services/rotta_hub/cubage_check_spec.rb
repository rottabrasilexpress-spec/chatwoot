require 'rails_helper'

describe RottaHub::CubageCheck do
  let(:contact) { create(:contact) }
  let(:http) { class_double(HTTParty) }

  def answer(*items)
    content = { itens: items }.to_json
    instance_double(HTTParty::Response, success?: true, parsed_response: { 'choices' => [{ 'message' => { 'content' => content } }] })
  end

  def check(list)
    described_class.new(contact, list, api_key: 'x', http: http).call
  end

  def item(line, name, extra = {})
    { n: line, nome: name, quantidade: 1, quantidade_informada: true, tabela: name, certeza: 'alta' }.merge(extra)
  end

  it 'uses the table, raises an outdated measure and estimates what is not there' do
    allow(http).to receive(:post).and_return(
      answer(item(1, 'Geladeira duplex', altura_cm: 180, largura_cm: 70, profundidade_cm: 70),
             item(2, 'Bicicleta', altura_cm: 100, largura_cm: 100, profundidade_cm: 50),
             item(3, 'Moto', tabela: '', altura_cm: 110, largura_cm: 80, profundidade_cm: 200))
    )

    rows = check("[1] Geladeira duplex\n[1] Bicicleta\n[1] Moto")['items']

    expect(rows.pluck('source')).to eq(%w[table raised ai])
    expect(rows.pluck('m3')).to eq([1.06, 0.56, 1.97])
  end

  it 'gives no number when the answer leaves a line out' do
    allow(http).to receive(:post).and_return(answer(item(1, 'Geladeira duplex')))

    expect { check("[1] Geladeira duplex\n[1] Cama") }.to raise_error(described_class::Error)
    expect(http).to have_received(:post).twice
  end

  it 'keeps the result beside the other attributes of the contact' do
    contact.update!(custom_attributes: { 'rotta_move_profile' => { 'items' => 'x' } })
    described_class.new(contact, 'x').save!({ 'm3' => 5.0, 'list_key' => 'x' })

    expect(contact.reload.custom_attributes['rotta_move_profile']).to eq('items' => 'x')
    expect(described_class.saved_for(contact)['m3']).to eq(5.0)
  end
end
