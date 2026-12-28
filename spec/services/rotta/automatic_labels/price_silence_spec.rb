require 'rails_helper'

RSpec.describe Rotta::AutomaticLabels::PriceSilence do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }

  before do
    %w[kelvin orcamento-feito].each { |title| create(:label, account: account, title: title) }
    conversation.update_labels(['orcamento-feito'])
    write(:outgoing, "ORÇAMENTO FINAL - ROTTA\nValor: R$ 3.000,00", 5.hours.ago)
    write(:incoming, 'O valor está muito alto', 4.hours.ago)
  end

  def write(type, content, created_at)
    create(:message, account: account, conversation: conversation, message_type: type, content: content, created_at: created_at)
  end

  it 'sends the request to the calculator after the silence' do
    described_class.new(write(:outgoing, 'Qual valor você tinha em mente?', 3.hours.ago)).call

    expect(conversation.reload.label_list).to include('kelvin')
    expect(conversation.messages.activity.last.content).to eq('Isabela adicionou kelvin')
  end

  it 'does nothing when the client went on writing' do
    asked = write(:outgoing, 'Qual valor você tinha em mente?', 3.hours.ago)
    write(:incoming, '2.500', 1.hour.ago)
    described_class.new(asked).call

    expect(conversation.reload.label_list).not_to include('kelvin')
  end
end
