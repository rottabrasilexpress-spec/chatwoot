require 'rails_helper'

RSpec.describe Rotta::AutomaticLabels::ArchiveResume do
  let(:account) { create(:account) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:classifier) { instance_double(Rotta::AutomaticLabels::HumanNeedClassifier) }
  let(:decision_class) { Rotta::AutomaticLabels::HumanNeedClassifier::ArchivedDecision }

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

  def judge(message, **options)
    described_class.new(message, classifier: classifier, **options).call
  end

  def ai_says(action, confidence: 0.9)
    allow(classifier).to receive(:archived_decision)
      .and_return(decision_class.new(action: action, confidence: confidence, reason: 'motivo'))
  end

  def archived_from(*labels)
    conversation.update!(additional_attributes: conversation.additional_attributes.to_h.merge('rotta_archived_previous_labels' => labels))
  end

  it 'lets the assistant answer a greeting without leaving the archive' do
    ai_says('responder')

    expect(judge(incoming('Bom dia'))).to have_attributes(action: :reply, trail: 'contato', source: 'ia')
  end

  it 'leaves the archive when the client is back to his move' do
    ai_says('trilha')

    expect(judge(incoming('Quero retomar o orçamento da mudança'))).to have_attributes(action: :leave, stage: 'primeiro-contato')
  end

  it 'never goes back to KELVIN by itself' do
    archived_from('kelvin')
    ai_says('trilha')

    expect(judge(incoming('Podemos continuar?'))).to have_attributes(action: :leave, stage: 'primeiro-contato')
  end

  it 'keeps the archive when the AI is not sure enough, and still answers' do
    ai_says('trilha', confidence: 0.4)

    expect(judge(incoming('hm'))).to have_attributes(action: :reply)
  end

  it 'keeps the archive and answers when the AI fails' do
    allow(classifier).to receive(:archived_decision).and_raise(Rotta::AutomaticLabels::HumanNeedClassifier::Error, 'timeout')

    expect(judge(incoming('Oi, voltei'))).to have_attributes(action: :reply)
    expect(judge(incoming('Não preciso mais, obrigado'))).to have_attributes(action: :quiet)
  end

  it 'does not take what WhatsApp writes by itself for the client' do
    expect(classifier).not_to receive(:archived_decision)

    ['[sticker]', '📌 Mensagem fixada', 'Obrigada ✏️ [Mensagem editada]'].each do |content|
      expect(judge(incoming(content))).to have_attributes(action: :quiet)
    end
  end

  it 'leaves alone who asks not to be contacted, even without the AI' do
    allow(classifier).to receive(:archived_decision).and_raise(Rotta::AutomaticLabels::HumanNeedClassifier::Error, 'timeout')

    expect(judge(incoming('Tirem meu número da lista'))).to have_attributes(action: :quiet)
  end

  it 'asks the AI about a "sim" that answers our question' do
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, content_type: :text,
                     status: :delivered, created_at: 1.hour.ago, content: 'Ainda precisa da mudança?')
    ai_says('trilha')

    expect(judge(incoming('Sim'))).to have_attributes(action: :leave)
  end

  it 'says nothing to a thanks, a deleted message or an auto reply' do
    expect(classifier).not_to receive(:archived_decision)

    expect(judge(incoming('Ok, obrigado'))).to have_attributes(action: :quiet)
    expect(judge(incoming('🗑️ [ Mensagem deletada ]'))).to have_attributes(action: :quiet)
  end

  it 'waits for what a voice note says' do
    message = incoming('[audio]')

    expect(judge(message)).to have_attributes(action: :listen)
    ai_says('silencio')
    expect(judge(message, spoken: 'já contratei outra empresa, obrigada')).to have_attributes(action: :quiet)
  end

  describe 'a client who got the quote' do
    before do
      archived_from('orcamento-feito')
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                       content_type: :text, status: :delivered, created_at: 1.day.ago,
                       content: "ORÇAMENTO FINAL - ROTTA\nValor: R$ 3.000,00")
      allow(classifier).to receive(:call).and_return(
        Rotta::AutomaticLabels::HumanNeedClassifier::Decision.new(needs_human: false, confidence: 0.9, category: 'ia', reason: 'nada')
      )
    end

    it 'stays archived when he only greets' do
      ai_says('responder')

      expect(judge(incoming('Bom dia !'))).to have_attributes(action: :reply, trail: 'orcamento')
    end

    it 'goes to Caio when he says he wants to close' do
      ai_says('trilha')

      result = judge(incoming('Bom dia, quero fechar'))

      expect(result).to have_attributes(action: :caio, reason: 'quer_fechar')
      expect(result.caio.recovered).to be(true)
    end

    it 'does not take the price in a refusal for a negotiation' do
      ai_says('silencio')

      expect(judge(incoming('Não cabe no meu orçamento, recebi uma proposta mais barata de outra empresa')))
        .to have_attributes(action: :quiet)
    end

    it 'goes back to Orçamento feito when only the AI reads a closing' do
      allow(classifier).to receive(:call).and_return(
        Rotta::AutomaticLabels::HumanNeedClassifier::Decision.new(needs_human: true, confidence: 0.9, category: 'quer_fechar', reason: 'voltou')
      )
      ai_says('trilha')

      expect(judge(incoming('Gostaria de retomar o contato'))).to have_attributes(action: :leave, stage: 'orcamento-feito')
    end

    it 'gives another day or a new quote back to the assistant' do
      expect(judge(incoming('Consigo mudar a data da mudança?'))).to have_attributes(action: :leave, stage: 'orcamento-feito')
      expect(judge(incoming('Pode refazer o orçamento sem o armário?'))).to have_attributes(action: :leave, reason: 'reajuste_com_a_ia')
    end
  end

  it 'leaves a client who had closed to the people' do
    archived_from('clientes-fechados')

    expect(judge(incoming('Bom dia, o caminhão chega que horas?'))).to have_attributes(action: :people)
  end

  it 'returns nothing for a conversation that is not archived' do
    conversation.update_labels(['primeiro-contato'])

    expect(judge(incoming('Bom dia'))).to be_nil
  end
end
