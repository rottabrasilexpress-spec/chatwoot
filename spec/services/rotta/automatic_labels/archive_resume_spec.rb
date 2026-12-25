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

  it 'gives a client who already got the quote and wants another day back to the assistant' do
    conversation.update!(additional_attributes: conversation.additional_attributes.to_h
                                                            .merge('rotta_archived_previous_labels' => ['orcamento-feito']))

    expect(judge(incoming('Consigo mudar a data da mudança?'))).to have_attributes(resume: true, stage: 'orcamento-feito')
    expect(judge(incoming('Quero fechar, mas preciso mudar a data'))).to have_attributes(resume: false, reason: 'pedido_para_o_caio')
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

  describe 'a client who got the quote' do
    before do
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                       content_type: :text, status: :delivered, created_at: 1.day.ago,
                       content: "ORÇAMENTO FINAL - ROTTA\nValor: R$ 3.000,00")
    end

    it 'goes back to Orçamento feito when he only greets' do
      expect(classifier).to receive(:resume_decision).with(anything, trail: 'orcamento')
                                                     .and_return(decision_class.new(resume: true, confidence: 0.9, reason: 'só cumprimentou'))

      result = judge(incoming('Bom dia !'))

      expect(result).to be_resume
      expect(result).to have_attributes(stage: 'orcamento-feito', trail: 'orcamento', source: 'ia')
    end

    it 'stays with Caio when the AI sees an evident intent' do
      allow(classifier).to receive(:resume_decision)
        .and_return(decision_class.new(resume: false, confidence: 0.9, reason: 'dúvida sobre o seguro'))

      expect(judge(incoming('O seguro cobre o sofá?'))).to have_attributes(resume: false, reason: 'ia_nao_retomar')
    end

    it 'never asks the AI when he wants to close or redo the quote' do
      expect(classifier).not_to receive(:resume_decision)

      expect(judge(incoming('Bom dia, quero fechar'))).to have_attributes(resume: false, reason: 'pedido_para_o_caio')
      expect(judge(incoming('Pode refazer o orçamento sem o armário?')))
        .to have_attributes(resume: true, reason: 'reajuste_com_a_ia', stage: 'orcamento-feito')
    end

    it 'resumes only a plain greeting when the AI fails' do
      allow(classifier).to receive(:resume_decision).and_raise(Rotta::AutomaticLabels::HumanNeedClassifier::Error, 'timeout')

      expect(judge(incoming('Boa tarde, tudo bem?'))).to have_attributes(resume: true, stage: 'orcamento-feito')
      expect(judge(incoming('Ok, obrigado'))).not_to be_resume
    end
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
