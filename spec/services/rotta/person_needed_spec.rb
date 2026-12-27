require 'rails_helper'

RSpec.describe Rotta::PersonNeeded do
  let(:account) { create(:account, id: 1) }
  let(:conversation) { create(:conversation, account: account) }
  let(:classifier) { instance_double(Rotta::AutomaticLabels::HumanNeedClassifier) }
  let(:person) { described_class.new(conversation, classifier: classifier) }
  let(:reason) { { 'category' => 'duvida_comercial', 'reason' => 'Cliente tem dúvida', 'applied_at' => 1.hour.ago.iso8601 } }

  before do
    conversation.additional_attributes = { described_class::KEY => reason }
    conversation.update_labels(['caio-atencao'])
  end

  def team_writes(text, source: 'chatwoot-human')
    create(:message, conversation: conversation, account: account, message_type: :outgoing, content: text,
                     content_attributes: { 'uazapi_track_source' => source })
  end

  def verdict(settled, confidence = 0.9)
    allow(classifier).to receive(:answered_decision).and_return(
      Rotta::AutomaticLabels::HumanNeedClassifier::AnsweredDecision.new(settled: settled, confidence: confidence, reason: 'x')
    )
  end

  it 'closes the notice and keeps the label once the team answers' do
    message = team_writes('O seguro cobre roubo e furto')
    verdict(true)

    expect(person.check).to eq(:answered)
    expect(person.info['answered']).to include('message_id' => message.id, 'how' => 'ia')
    expect(conversation.reload.label_list).to include('caio-atencao')
  end

  it 'asks when it is not sure, and only once for each message' do
    message = team_writes('Tudo certo por aqui')
    verdict(true, 0.4)

    expect(person.check).to eq(:asked)
    expect(person.info['asked']).to eq(message.id)
    expect(described_class.new(conversation, classifier: classifier).check).to eq(:already_asked)
  end

  it 'keeps what a person closed, even when the AI was still reading' do
    team_writes('Vou ver com o motorista')
    allow(classifier).to receive(:answered_decision) do
      described_class.new(Conversation.find(conversation.id)).resolve!(create(:user, account: account, name: 'Caio'))
      Rotta::AutomaticLabels::HumanNeedClassifier::AnsweredDecision.new(settled: false, confidence: 0.9, reason: 'x')
    end

    expect(person.check).to eq(:nothing)
    expect(person.info['answered']).to include('how' => 'pessoa', 'by' => 'Caio')
  end

  it 'takes back only what a person closed' do
    person.resolve!(create(:user, account: account))
    person.reopen!
    expect(person).to be_pending

    team_writes('O seguro cobre roubo e furto')
    verdict(true)
    person.check
    person.reopen!
    expect(person).to be_answered
  end

  it 'does not count the assistant nor "só um momento"' do
    team_writes('O seguro cobre roubo e furto', source: 'n8n')
    team_writes('Oi! Só um momento, já verifico')

    expect(person.check).to eq(:nothing)
  end

  it 'forgets an old reason when a person puts the label again' do
    conversation.update_labels([])
    travel 20.minutes
    conversation.update_labels(['caio-atencao'])

    expect(conversation.additional_attributes[described_class::KEY]).to include('source' => 'manual')
    expect(conversation.additional_attributes[described_class::KEY]).not_to have_key('category')
  end
end
