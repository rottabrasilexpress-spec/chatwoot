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

  def client_writes(text)
    create(:message, conversation: conversation, account: account, message_type: :incoming, content: text)
  end

  def needs_somebody(needed)
    allow(classifier).to receive(:returned_decision).and_return(
      Rotta::AutomaticLabels::HumanNeedClassifier::ReturnedDecision.new(needed: needed, reason: 'x')
    )
  end

  it 'leaves with the answer of the team, without the AI, and keeps the label' do
    message = team_writes('Estou verificando com o motorista, vou pedir para ele contar certinho')

    expect(person.check).to eq(:answered)
    expect(person.info['answered']).to include('message_id' => message.id, 'how' => 'resposta')
    expect(conversation.reload.label_list).to include('caio-atencao')
  end

  it 'reads what the client wrote after the answer once the team had time to answer' do
    team_writes('Pode ser dia 10')
    travel 1.minute
    message = client_writes('E o contrato?')

    expect { person.check }.to have_enqueued_job(Rotta::PersonReturnJob).with(conversation.id, message.id, nil)
  end

  it 'comes back for something new and not for a thank you' do
    team_writes('Pode ser dia 10')
    person.check
    travel 1.minute
    thanks = client_writes('Ok, obrigado')
    needs_somebody(false)
    expect(person.came_back!(thanks.id)).to eq(:quiet)
    expect(person).to be_answered

    question = client_writes('E o contrato?')
    needs_somebody(true)
    expect(person.came_back!(question.id)).to eq(:returned)
    expect(person.info).to include('category' => 'sem_resposta', 'message_id' => question.id)
  end

  it 'does not come back for what was there before somebody closed it' do
    message = client_writes('Segue o documento')
    travel 1.minute
    person.resolve!(create(:user, account: account))

    expect(person.came_back!(message.id)).to eq(:answered)
    expect(person).to be_answered
  end

  it 'takes back only what a person closed' do
    person.resolve!(create(:user, account: account))
    person.reopen!
    expect(person).to be_pending

    team_writes('O seguro cobre roubo e furto')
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
