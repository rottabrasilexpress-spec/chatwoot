require 'rails_helper'

RSpec.describe Rotta::AutomaticLabels::RouteDeclineArchive do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account, channel: create(:channel_api, account: account)) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:sentence) do
    'Contagem pra Contagem. A Rotta é focada em mudanças interestaduais e de longa distância, então mudança dentro ' \
      'da mesma cidade ou entre cidades muito próximas fica fora do nosso atendimento.'
  end

  before do
    %w[arquivado kelvin clientes-fechados].each { |title| create(:label, account: account, title: title) }
    conversation.update_labels(['kelvin'])
  end

  def message(type, content, created_at: Time.current, **attributes)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: type,
                     content_type: :text, content: content, created_at: created_at, **attributes)
  end

  def run(item, recheck: false)
    described_class.new(item, recheck: recheck).call
  end

  it 'archives when the client says nothing or only thanks' do
    decline = message(:outgoing, sentence, created_at: 2.minutes.ago)
    message(:incoming, 'Ok, obrigada', created_at: 1.minute.ago)

    2.times { run(decline) }

    expect(conversation.reload.label_list).to eq(['arquivado'])
    expect(account.rotta_automatic_label_logs.where(event_key: "#{decline.id}:route_decline_archive", status: 'applied').count).to eq(1)
  end

  it 'waits for a second look when the client corrects the route' do
    decline = message(:outgoing, sentence, created_at: 2.minutes.ago)
    message(:incoming, 'Não, é de Contagem pra Salvador', created_at: 1.minute.ago)

    expect(run(decline)).to eq(:continued)
    expect(conversation.reload).not_to be_rotta_archived
  end

  it 'keeps the conversation on the second look when a pre-quote was sent' do
    decline = message(:outgoing, sentence, created_at: 40.minutes.ago)
    message(:incoming, 'É pra Salvador', created_at: 38.minutes.ago)
    message(:outgoing, '🚚 *PRÉ-ORÇAMENTO — ROTTA BRASIL EXPRESS*', created_at: 36.minutes.ago)

    run(decline, recheck: true)

    expect(conversation.reload).not_to be_rotta_archived
  end

  it 'never touches closed clients nor clients with a final quote' do
    decline = message(:outgoing, sentence)
    conversation.update_labels(['clientes-fechados'])
    run(decline)
    expect(conversation.reload.label_list).to eq(['clientes-fechados'])

    conversation.update_labels(['kelvin'])
    message(:outgoing, '*ORÇAMENTO FINAL - ROTTA BRASIL EXPRESS*', created_at: 1.day.ago)
    run(message(:outgoing, sentence))
    expect(conversation.reload.label_list).to eq(['kelvin'])
  end

  it 'only takes the sentence about the route' do
    expect(described_class.candidate?(message(:outgoing, sentence))).to be(true)
    expect(described_class.candidate?(message(:outgoing, 'Piano fica fora do nosso atendimento.'))).to be(false)
    expect(described_class.candidate?(message(:outgoing, "#{sentence} De qual cidade pra qual?"))).to be(false)
    expect(described_class.candidate?(message(:incoming, sentence))).to be(false)
  end
end
