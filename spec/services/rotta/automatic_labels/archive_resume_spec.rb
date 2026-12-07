require 'rails_helper'

RSpec.describe Rotta::AutomaticLabels::ArchiveResume do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:classifier) { instance_double(Rotta::AutomaticLabels::HumanNeedClassifier) }
  let(:decision_class) { Rotta::AutomaticLabels::HumanNeedClassifier::ResumeDecision }

  before do
    allow(Rotta::AutomaticLabels::HumanNeedClassifier).to receive(:available?).and_return(true)
    conversation.update_labels(['arquivado'])
    conversation.reload
    conversation.update!(additional_attributes: conversation.additional_attributes.to_h
                                                            .merge('rotta_archived_previous_labels' => ['ultimo-contato']))
  end

  def incoming(content)
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: conversation.contact,
                     message_type: :incoming, content_type: :text, content: content)
  end

  def judge(message)
    described_class.new(message, classifier: classifier).call
  end

  it 'resumes when the AI says the client came back to quote' do
    allow(classifier).to receive(:resume_decision)
      .and_return(decision_class.new(resume: true, confidence: 0.9, reason: 'cliente voltou'))

    result = judge(incoming('Bom dia'))

    expect(result).to be_resume
    expect(result).to have_attributes(stage: 'primeiro-contato', trail: 'contato', source: 'ia')
  end

  it 'keeps the archive when the AI is not sure enough' do
    allow(classifier).to receive(:resume_decision)
      .and_return(decision_class.new(resume: true, confidence: 0.4, reason: 'talvez'))

    expect(judge(incoming('hm'))).not_to be_resume
  end

  it 'falls back to the rules when the AI fails' do
    allow(classifier).to receive(:resume_decision).and_raise(Rotta::AutomaticLabels::HumanNeedClassifier::Error, 'timeout')

    expect(judge(incoming('Oi, voltei'))).to be_resume
    expect(judge(incoming('Não preciso mais, obrigado'))).not_to be_resume
  end

  it 'never asks the AI about a client who got the quote' do
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                     content_type: :text, status: :delivered, created_at: 1.day.ago,
                     content: "ORÇAMENTO FINAL - ROTTA\nValor: R$ 3.000,00")
    expect(classifier).not_to receive(:resume_decision)

    result = judge(incoming('Bom dia'))

    expect(result).not_to be_resume
    expect(result).to have_attributes(reason: 'ja_recebeu_orcamento', trail: 'orcamento')
  end

  it 'leaves a request for Caio to Caio' do
    expect(classifier).not_to receive(:resume_decision)

    expect(judge(incoming('Quero falar com um atendente'))).to have_attributes(resume: false, reason: 'pedido_para_o_caio')
  end

  it 'returns nothing for a conversation that is not archived' do
    conversation.update_labels(['primeiro-contato'])

    expect(judge(incoming('Bom dia'))).to be_nil
  end
end
