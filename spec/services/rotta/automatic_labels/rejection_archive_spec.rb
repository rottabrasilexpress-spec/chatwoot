require 'rails_helper'

RSpec.describe Rotta::AutomaticLabels::RejectionArchive do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account, channel: create(:channel_api, account: account)) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:classifier) { instance_double(Rotta::AutomaticLabels::HumanNeedClassifier) }
  let(:decision_class) { Rotta::AutomaticLabels::HumanNeedClassifier::RejectionDecision }

  before do
    %w[arquivado caio-atencao orcamento-feito].each { |title| create(:label, account: account, title: title) }
    allow(Rotta::AutomaticLabels::HumanNeedClassifier).to receive(:available?).and_return(true)
    allow(RottaAiStatus::RemoteJid).to receive(:for).and_return('5521999999999@s.whatsapp.net')
    conversation.update_labels(['orcamento-feito'])
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                     content_type: :text, created_at: 1.day.ago, content: "ORÇAMENTO FINAL - ROTTA\nValor: R$ 3.000,00")
  end

  def incoming(content, created_at: Time.current)
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: conversation.contact,
                     message_type: :incoming, content_type: :text, content: content, created_at: created_at)
  end

  def decide(rejection: true, confidence: 0.95, kind: 'fechou_com_outra')
    allow(classifier).to receive(:rejection_decision)
      .and_return(decision_class.new(rejection: rejection, confidence: confidence, kind: kind, reason: 'teste'))
  end

  def run(message)
    described_class.new(message, classifier: classifier).call
  end

  def log(message)
    account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:rejection_archive")
  end

  it 'says goodbye and archives a client who closed with another company' do
    decide
    message = incoming('Já fechei com outra empresa, obrigado')

    2.times { run(message) }

    conversation.reload
    expect(conversation).to be_rotta_archived
    farewells = conversation.messages.where(message_type: :outgoing).select { |m| m.additional_attributes['rotta_rejection_farewell'] }
    expect(farewells.size).to eq(1)
    expect(farewells.first.content).to include('tirar você das nossas mensagens')
    expect(farewells.first.sender).to be_nil
    expect(conversation.additional_attributes['rotta_rejection_archive']).to include('message_id' => message.id, 'tipo' => 'fechou_com_outra')
    expect(log(message)).to have_attributes(status: 'applied')
  end

  it 'keeps the conversation when the AI does not confirm' do
    decide(rejection: false, confidence: 0.9)
    message = incoming('Não preciso mais, obrigado')

    run(message)

    expect(conversation.reload).not_to be_rotta_archived
    expect(log(message).metadata).to include('reason' => 'ia_nao_confirmou')
  end

  it 'keeps the conversation when the AI is not sure enough' do
    decide(confidence: 0.7)
    message = incoming('Não preciso mais, obrigado')

    run(message)

    expect(conversation.reload).not_to be_rotta_archived
  end

  it 'never asks the AI about a message that is not a refusal' do
    expect(classifier).not_to receive(:rejection_decision)
    message = incoming('Não vou precisar de ajudante')

    run(message)

    expect(log(message).metadata).to include('reason' => 'sem_recusa')
  end

  it 'leaves Caio Atenção to a person' do
    expect(classifier).not_to receive(:rejection_decision)
    conversation.update_labels(%w[orcamento-feito caio-atencao])
    message = incoming('Desisti da mudança')

    run(message)

    expect(conversation.reload.label_list).to include('caio-atencao')
    expect(log(message).metadata).to include('reason' => 'etiqueta_de_atendimento')
  end

  it 'waits when the client went on writing' do
    expect(classifier).not_to receive(:rejection_decision)
    message = incoming('Já fechei com outra empresa', created_at: 20.seconds.ago)
    incoming('Mas qual seria o valor sem a montagem?')

    run(message)

    expect(log(message).metadata).to include('reason' => 'cliente_continuou')
  end

  it 'does nothing when the company already answered' do
    expect(classifier).not_to receive(:rejection_decision)
    message = incoming('Desisti da mudança', created_at: 20.seconds.ago)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                     content_type: :text, content: 'Poxa, posso te ajudar com outro valor?')

    run(message)

    expect(log(message).metadata).to include('reason' => 'ja_respondido')
  end

  it 'leaves the client to a person who wrote recently' do
    expect(classifier).not_to receive(:rejection_decision)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                     content_type: :text, sender: create(:user, account: account), created_at: 30.minutes.ago,
                     content: 'Conseguimos um desconto para você',
                     content_attributes: { 'uazapi_track_source' => 'chatwoot-human' })
    message = incoming('Não tenho interesse')

    run(message)

    expect(log(message).metadata).to include('reason' => 'atendimento_humano')
  end

  it 'does not take the assistant for a person' do
    decide(kind: 'sem_interesse')
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                     content_type: :text, sender: create(:user, account: account), created_at: 30.minutes.ago,
                     content: 'Passando só para saber se ficou alguma dúvida', content_attributes: { 'uazapi_track_source' => '' })
    message = incoming('Não tenho interesse')

    run(message)

    expect(conversation.reload).to be_rotta_archived
  end

  it 'uses the farewell for the kind of refusal' do
    expect(described_class.farewell_for('pediu_para_parar')).to include('pedido anotado')
    expect(described_class.farewell_for('preco')).to include('sinceridade')
    expect(described_class.farewell_for('desconhecido')).to eq(described_class::DEFAULT_FAREWELL)
  end
end
