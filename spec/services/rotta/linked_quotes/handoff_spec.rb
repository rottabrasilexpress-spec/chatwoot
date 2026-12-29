require 'rails_helper'

RSpec.describe Rotta::LinkedQuotes::Handoff do
  let(:account) { create(:account, rotta_automatic_labels: { caio_attention: true }) }
  let(:inbox) { create(:inbox, account: account, channel: create(:channel_api, account: account)) }
  let(:profile) { { 'origin' => 'Santos/SP', 'destination' => 'Uberlândia/MG', 'move_date' => '18/01/2027', 'budget_value' => 'R$ 4.890,00' } }
  let(:ana) { create(:contact, account: account, name: 'Ana Teste', phone_number: '+5511900001101', custom_attributes: { 'rotta_move_profile' => profile }) }
  let(:talk) { create(:conversation, account: account, inbox: inbox, contact: ana) }
  let(:reader) { instance_double(Rotta::LinkedQuotes::Reader, brief: { 'text' => 'Ana pediu e Marcos continua.', 'missing' => [] }) }
  let(:handoff) { described_class.new(talk, reader: reader) }
  let(:done) { RottaFollowUp::AdminClient::Response.new(status: 200, body: { 'ok' => true }) }

  before do
    %w[caio-atencao orcamento-feito orcamento-tentativa-3 primeiro-contato].each { |title| create(:label, account: account, title: title) }
    allow(ENV).to receive(:fetch).and_call_original
    allow(ENV).to receive(:fetch).with('ROTTABRASIL_CHATWOOT_ACCOUNT_ID', '1').and_return(account.id.to_s)
    allow(RottaHub::QuoteHistory).to receive(:new).and_return(instance_double(RottaHub::QuoteHistory, call: nil))
    allow(RottaHub::WhatsappCheck).to receive(:new).and_return(instance_double(RottaHub::WhatsappCheck, call: { status: 'found' }))
    allow(RottaFollowUp::AdminClient).to receive(:post).and_return(done)
    allow(RottaAiStatus::Client).to receive(:new).and_return(instance_double(RottaAiStatus::Client, statuses_for: {}))
    allow(Rotta::LinkedQuotes::Reader).to receive(:new).and_return(reader)
    talk.update_labels(['orcamento-tentativa-3'])
    travel_to Time.zone.parse('2027-01-05 15:00:00 -0300')
  end

  def write(conversation, content)
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: conversation.contact,
                     message_type: :incoming, content_type: :text, content: content)
  end

  def said(action, **rest)
    details = { action: action, same_person: false, name: 'Marcos', relation: 'esposo', confidence: 0.95 }.merge(rest)
    allow(reader).to receive(:passed).and_return(Rotta::LinkedQuotes::Reader::Passed.new(**details))
  end

  def marcos
    account.contacts.find_by(phone_number: '+5534900003181')
  end

  it 'reads the phones as people type them, and never a document' do
    expect(described_class.numbers('pelo (34) 9 0000-3181 ou 5511900002222')).to eq(%w[34900003181 11900002222])
    expect(described_class.numbers('CPF 123.456.789-09, CEP 38050-000, R$ 4.890,00')).to be_empty
  end

  it 'links who goes on, moves the stage and keeps that person in Caio Atenção' do
    said('continuar')
    expect(handoff.passed(write(talk, 'podemos continuar pelo contato 34900003181? É do meu esposo'))).to eq(:vinculado)

    his = marcos.conversations.first
    expect(his.label_list).to match_array(%w[orcamento-feito caio-atencao])
    expect(Rotta::PersonNeeded.new(his)).not_to be_pending
    expect(talk.reload.label_list).to be_empty
    expect(marcos.custom_attributes['rotta_move_profile']).to include(profile)
    expect(Rotta::LinkedCallJob).to have_been_enqueued.with(talk.id, marcos.id)
  end

  it 'calls once, and not at all when he wrote first' do
    said('continuar')
    handoff.passed(write(talk, 'fala com 34900003181'))
    2.times { handoff.call_other(marcos) }
    expect(RottaFollowUp::AdminClient).to have_received(:post).with(anything, hash_including(acao: 'chamar', texto: /Marcos! Aqui é a Isabela.*Ana me passou/)).once
  end

  it 'only links when the other person is already talking' do
    said('continuar')
    handoff.passed(write(talk, 'fala com 34900003181'))
    write(marcos.conversations.first, 'Oi, sou o esposo da Ana')
    handoff.call_other(marcos)
    expect(RottaFollowUp::AdminClient).not_to have_received(:post).with(anything, hash_including(acao: 'chamar'))
  end

  it 'never opens the move of another client by the number' do
    other = create(:contact, account: account, name: 'Bruna Teste', phone_number: '+5534900003181', custom_attributes: { 'rotta_move_profile' => profile })
    create(:conversation, account: account, inbox: inbox, contact: other)
    said('continuar')
    expect(handoff.passed(write(talk, 'fala com 34900003181'))).to eq(:equipe)
    expect(Rotta::LinkedQuotes::Store.links(ana.reload)).to be_empty
  end

  it 'puts everything back when the number was wrong' do
    said('continuar')
    handoff.passed(write(talk, 'fala com 34900003181'))
    his = marcos.conversations.first
    expect(described_class.new(his).wrong(write(his, 'Aqui não tem nenhuma Ana, é engano'))).to eq(:engano)

    expect(talk.reload.label_list).to eq(['orcamento-tentativa-3'])
    expect(his.reload.label_list).to be_empty
    expect(marcos.custom_attributes['rotta_move_profile']).to be_blank
    expect(RottaFollowUp::AdminClient).to have_received(:post).with(anything, hash_including(acao: 'chamar', texto: /engano/))
  end

  it 'does nothing for the phone of whoever will receive the move' do
    said('nao')
    expect(handoff.passed(write(talk, 'quem recebe é minha mãe 34900003181'))).to eq(:nada)
    expect(marcos).to be_nil
  end

  it 'shows every step of the link on the two contacts' do
    said('continuar')
    handoff.passed(write(talk, 'fala com 34900003181'))
    link = Rotta::LinkedQuotes::Store.link(ana.reload, marcos.id)
    expect(link['steps'].pluck('key')).to eq(%w[ligar orcamento perfil etiqueta caio leitura chamada])
    expect(link['steps'].pluck('state')).to all(match(/done|skipped|waiting/))
    expect(link['brief']['text']).to be_present
  end

  it 'links and calls a new number typed by the team' do
    person = handoff.by_hand('(34) 90000-3181', 'Marcos')
    expect(person.conversations.count).to eq(1)
    expect(handoff.by_hand('123', 'X')).to be_nil
  end

  it 'calls again only after a message that did not leave' do
    said('continuar')
    handoff.passed(write(talk, 'fala com 34900003181'))
    expect { handoff.call_again(marcos) }.not_to have_enqueued_job(Rotta::LinkedCallJob)
    Rotta::LinkedQuotes::Store.annotate!(marcos, ana, 'call' => { 'status' => 'failed' })
    expect { handoff.call_again(marcos) }.to have_enqueued_job(Rotta::LinkedCallJob)
    expect(Rotta::LinkedQuotes::Store.link(ana.reload, marcos.id)['call']).to include('status' => 'waiting', 'retry' => 1)
  end

  it 'takes back a number typed by the team, without writing to the client' do
    talk_of_marcos = create(:conversation, account: talk.account, inbox: talk.inbox, contact: marcos)
    Rotta::LinkedQuotes::Store.link!(came: marcos, quoted: ana, state: Rotta::LinkedQuotes::CONFIRMED, source: 'equipe', force: true, call: { 'status' => 'sent' })
    expect(Rotta::LinkedQuotes::Carry).not_to receive(:n8n).with('chamar', anything)
    expect(described_class.new(talk_of_marcos, reader: reader).wrong(write(talk_of_marcos, 'é engano'))).to eq(:engano)
  end
end
