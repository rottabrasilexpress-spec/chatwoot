require 'rails_helper'

RSpec.describe Rotta::AutomaticLabels::Postponed do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:message) { create(:message, account: account, conversation: conversation, message_type: :incoming, content: 'somente no ano que vem') }
  let(:classifier) { instance_double(Rotta::AutomaticLabels::HumanNeedClassifier) }
  let(:queue) { instance_double(RottaFollowUp::Future, set: {}) }

  before { %w[mudanca-futura kelvin orcamento-feito].each { |title| create(:label, account: account, title: title) } }

  def decide(**fields)
    decision = Rotta::AutomaticLabels::HumanNeedClassifier::PostponedDecision.new(later: true, confidence: 0.95, said: 'x', reason: 'y', **fields)
    allow(classifier).to receive(:postponed_decision).and_return(decision)
  end

  def run(text = 'somente no ano que vem')
    described_class.new(message, classifier: classifier, queue: queue).call(text, { recent_messages: [] })
  end

  it 'moves the client, with the month he gave' do
    decide(month: 3.months.from_now.strftime('%Y-%m'))
    conversation.update_labels(['orcamento-feito'])

    expect(run).to include('adiou' => 'aplicado')
    expect(conversation.reload.label_list).to eq(['mudanca-futura'])
    expect(queue).to have_received(:set).with(conversation, hash_including(precision: 'month', typed: false))
  end

  it 'leaves alone who passed the move to another person' do
    allow(Rotta::LinkedQuotes::Store).to receive(:handed_over?).and_return(true)

    expect(run).to eq('adiou' => 'segue_com_outra_pessoa')
    expect(conversation.reload.label_list).to be_empty
  end

  it 'leaves alone a client who still waits for a value' do
    decide
    conversation.update_labels(%w[orcamento-feito kelvin])

    expect(run).to be_nil
  end

  it 'does not take an answer of the first questions for a delay' do
    expect(described_class.collecting?('ainda sem data', 'Qual a data da mudança?', ['primeiro-contato'])).to be(true)
    expect(described_class.collecting?('só ano que vem', 'Qual a data da mudança?', ['primeiro-contato'])).to be(false)
  end
end
