require 'rails_helper'

RSpec.describe Rotta::AutomaticLabels::ClosingNotice do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account, name: 'Marina Exemplo', phone_number: '+5511900000000') }
  let(:conversation) { create(:conversation, account: account, contact: contact) }
  let(:message) { create(:message, account: account, conversation: conversation, message_type: :incoming, content: 'Vamos fechar!') }
  let(:decision) { Rotta::AutomaticLabels::HumanNeedClassifier::ClosedExitDecision }
  let(:classifier) { instance_double(Rotta::AutomaticLabels::HumanNeedClassifier) }
  let(:http) { class_double(HTTParty, post: instance_double(HTTParty::Response, success?: true, code: 200)) }

  def notify
    described_class.new(message, 'quer_fechar', classifier: classifier, http_client: http).call
  end

  it 'calls Caio once when the client is closing' do
    allow(classifier).to receive(:closing_decision).and_return(decision.new(alert: true, confidence: 0.95, reason: 'quer fechar'))
    2.times { notify }
    expect(http).to have_received(:post).once.with(a_string_ending_with('/send/menu'), hash_including(body: /Marina Exemplo/))
  end

  it 'stays quiet when the client is only asking' do
    allow(classifier).to receive(:closing_decision).and_return(decision.new(alert: false, confidence: 0.9, reason: 'só perguntou'))
    notify
    expect(http).not_to have_received(:post)
  end

  it 'calls Caio for a client with KELVIN only once Caio Atenção is there' do
    allow(classifier).to receive(:closing_decision).and_return(decision.new(alert: true, confidence: 0.95, reason: 'quer fechar'))
    conversation.update!(label_list: ['kelvin'])
    notify
    expect(http).not_to have_received(:post)

    conversation.update!(label_list: %w[kelvin caio-atencao])
    message.reload
    notify
    expect(http).to have_received(:post).once
    expect(classifier).to have_received(:closing_decision)
      .with(hash_including(hint: Rotta::AutomaticLabels::CaioDecision::KELVIN_NOTE))
  end

  it 'stays quiet for a client who already closed' do
    conversation.update!(label_list: ['clientes-fechados'])
    notify
    expect(http).not_to have_received(:post)
  end
end
