require 'rails_helper'

RSpec.describe Rotta::LinkedQuotes::Request do
  let(:account) { create(:account, rotta_automatic_labels: { caio_attention: true }) }
  let(:inbox) { create(:inbox, account: account, channel: create(:channel_api, account: account)) }
  let(:profile) { { 'origin' => 'Santo André/SP', 'destination' => 'Curitiba/PR', 'move_date' => '18/01/2027', 'budget_value' => 'R$ 4.850,00' } }
  let(:ana) { create(:contact, account: account, name: 'Ana Teste', phone_number: '+5511900001101', custom_attributes: { 'rotta_move_profile' => profile }) }
  let(:jose) { create(:contact, account: account, name: 'José Teste', phone_number: '+5511900007001') }
  let(:quoted) { create(:conversation, account: account, inbox: inbox, contact: ana) }
  let(:speaker) { create(:conversation, account: account, inbox: inbox, contact: jose) }
  let(:route) { { 'origin' => 'Santo André', 'destination' => 'Curitiba' } }

  before do
    create(:label, account: account, title: 'caio-atencao')
    allow(RottaHub::QuoteHistory).to receive(:new).and_return(instance_double(RottaHub::QuoteHistory, call: nil))
    quoted
    write(speaker, 'Minha esposa já fez o orçamento')
  end

  def write(conversation, content)
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: conversation.contact,
                     message_type: :incoming, content_type: :text, content: content)
  end

  def ask(**said)
    speaker.contact.reload
    params = { 'phone' => '11 90000-1101', 'name' => 'Ana', 'relation' => 'esposa', 'details' => route }.merge(said.stringify_keys)
    described_class.new(speaker, params).call.as_json
  end

  def state(one, other)
    Rotta::LinkedQuotes::Store.link(one.reload, other.id)&.dig('state')
  end

  it 'confirms with phone, name and route, links both sides and calls Caio once' do
    expect(ask).to include('status' => 'confirmed', 'person' => { 'first_name' => 'Ana' }, 'quote' => include('price' => 4850.0))
    expect(ask).to include('status' => 'already_linked')
    expect([state(ana, jose), state(jose, ana)]).to eq(%w[confirmed confirmed])
    expect(ana.reload.custom_attributes['rotta_move_profile']).to eq(profile)
    expect(speaker.reload.label_list).to include('caio-atencao')
    expect(quoted.reload.label_list).not_to include('caio-atencao')
    expect(speaker.additional_attributes['rotta_caio_attention'])
      .to include('category' => 'vinculo', 'reason' => 'Veio falar da mudança que a esposa (Ana) cotou')
    expect(account.rotta_automatic_label_logs.where(automation_key: 'caio_linked_quote', status: 'applied').count).to eq(1)
  end

  it 'tells nothing before the move is proven' do
    [ask(details: {}), ask(details: { 'origin' => 'Osasco', 'destination' => 'Natal' }), ask(name: 'Roberta'), ask(phone: '')].each do |answer|
      expect(answer.keys - %w[ask]).to match_array(%w[status guidance])
      expect(answer['guidance']).not_to match(/Ana|Santo|Curitiba|4\.850|18/)
    end
  end

  it 'never confirms a right route with a wrong day' do
    expect(ask(details: route.merge('date' => '25/01'))).to include('status' => 'needs_detail', 'ask' => 'route')
    expect(state(jose, ana)).to be_nil

    expect(ask(details: route.merge('date' => '26/01'))).to include('status' => 'ask_team')
    expect(state(jose, ana)).to eq('doubt')
  end

  it 'counts three numbers a day' do
    %w[4441 4442 4443].each { |number| ask(phone: "11 90000-#{number}") }
    expect(ask).to include('status' => 'ask_team')

    travel 25.hours
    expect(ask).to include('status' => 'confirmed')
  end

  it 'stops for good after six wrong details about the same person' do
    6.times do |index|
      travel 25.hours if index.positive? && (index % 2).zero?
      ask(details: { 'date' => "#{index + 1}/02" })
    end
    travel 25.hours

    expect(ask).to include('status' => 'ask_team')
  end

  it 'hands over to the team when somebody asks for secrecy' do
    expect(ask(customer_text: 'não conta pra ela que eu chamei')).to include('status' => 'ask_team')
    expect(state(jose, ana)).to be_nil
  end

  it 'takes the name of the other person for "ela"' do
    expect(ask(customer_text: 'n conta pra Ana que chamei')).to include('status' => 'ask_team')
  end

  ['não quero q ela saiba', 'não menciona meu contato pra ela', 'ela me bloqueou', 'não estamos mais juntos', 'terminamos', 'tenho uma ordem de restrição',
   'ela me denunciou', 'sou o ex', 'ela trocou de número e não me passou'].each do |text|
    it "leaves it to the team after \"#{text}\"" do
      expect(ask(customer_text: text)).to include('status' => 'ask_team')
    end
  end

  ['terminamos de encaixotar', 'a Ana deixou eu resolver', 'entre nós dois são 20 caixas',
   'ela trocou de número, o novo é esse que mandei'].each do |text|
    it "goes on after \"#{text}\"" do
      expect(ask(customer_text: text)).to include('status' => 'confirmed')
    end
  end

  ['meu marido não sabe dessa mudança', 'se ele ligar diz que não me conhece', 'só fala comigo, com mais ninguém',
   'ele me agride', 'é uma situação de violência', 'não informem meu endereço a terceiros'].each do |text|
    it "keeps the quote of who wrote \"#{text}\"" do
      write(quoted, text)
      expect(ask).to include('status' => 'ask_team')
    end
  end

  it 'reads the mark of the assistant at the end of a long text' do
    expect(ask(customer_text: "#{'oi, tudo bem? ' * 200}\nsegredo: frase")).to include('status' => 'ask_team')
  end

  it 'does not read a thank you as a fight' do
    write(quoted, 'muito brigada pelo orçamento')
    expect(ask(customer_text: 'brigada!')).to include('status' => 'confirmed')
    travel 1.minute
    write(quoted, 'brigada!')
    expect(ask(phone: '')).to include('status' => 'already_linked')
  end

  it 'stops telling once whoever asked for the quote denies it' do
    ask
    travel 1.minute
    write(quoted, 'Não conheço esse número')

    expect(ask(phone: '')).to include('status' => 'ask_team')
    expect([state(ana, jose), state(jose, ana)]).to eq(%w[doubt doubt])
    expect(Rotta::LinkedQuotes::Context.new(speaker).text).to include('EM DÚVIDA')
  end

  it 'does not link again what the team undid' do
    ask
    Rotta::LinkedQuotes::Store.undo!(ana, jose, by: 'Caio')

    expect(ask).to include('status' => 'ask_team')
    expect([state(ana, jose), state(jose, ana)]).to eq([nil, nil])
  end

  it 'finds an archived client and sends a finished move to the team' do
    quoted.update_labels(['arquivados'])
    expect(ask).to include('status' => 'confirmed')

    Rotta::LinkedQuotes::Store.undo!(ana, jose, by: 'Caio')
    Rotta::LinkedQuotes::Store.link!(came: jose, quoted: ana, state: 'confirmed', force: true)
    quoted.update_labels(['finalizados'])
    expect(ask).to include('status' => 'ask_team')
  end

  it 'warns the team, and only the team, when the number is not found twice' do
    expect(ask(phone: '11 90000-4444')).to include('status' => 'not_found')
    expect(speaker.reload.label_list).to be_empty
    write(speaker, 'É esse mesmo')

    expect(ask(phone: '11 90000-4444').keys).to match_array(%w[status guidance ask again])
    expect(speaker.reload.label_list).to include('caio-atencao')
    expect(state(jose, ana)).to eq('doubt')
  end

  it 'keeps one link and one warning when two requests arrive together' do
    expect(Rotta::LinkedQuotes::Store.warn_once!(jose, 'x')).to be(true)
    expect(Rotta::LinkedQuotes::Store.warn_once!(jose, 'x')).to be(false)
    first = Rotta::LinkedQuotes::Store.link!(came: jose, quoted: ana, state: 'confirmed')
    second = Rotta::LinkedQuotes::Store.link!(came: jose, quoted: ana, state: 'confirmed')
    expect([first, second]).to eq(%i[created kept])
  end
end
