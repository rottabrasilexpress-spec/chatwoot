require 'rails_helper'

# A client who already closed and gives up must always reach a person, with or
# without the word "cancelar".
RSpec.describe Rotta::AutomaticLabels::CaioDecision do
  let(:classifier_class) { Rotta::AutomaticLabels::HumanNeedClassifier }
  let(:classifier) { instance_double(classifier_class) }
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }

  before { allow(classifier_class).to receive(:available?).and_return(true) }

  def outcome(text, labels: ['clientes-fechados'], llm: true)
    message = create(:message, account: account, inbox: conversation.inbox, conversation: conversation,
                               sender: conversation.contact, message_type: :incoming, content_type: :text, content: text)
    described_class.new(message, llm: llm, classifier: classifier, labels: labels).call
  end

  def answer(alert, confidence)
    classifier_class::ClosedExitDecision.new(alert: alert, confidence: confidence, reason: 'motivo')
  end

  ['Desisti da mudança', 'Fechei com outra empresa', 'Não vou mais me mudar', 'Podem devolver meu dinheiro?',
   'Quero meu sinal de volta', 'Desisti de levar o sofá'].each do |text|
    it "calls Caio when the AI confirms: #{text}" do
      allow(classifier).to receive(:closed_exit_decision).and_return(answer(true, 0.95))

      expect(outcome(text)).to have_attributes(apply: true, category: 'reclamacao', phase: 'closed', source: 'ia')
    end
  end

  it 'stays quiet when the words are about something else' do
    allow(classifier).to receive(:closed_exit_decision).and_return(answer(false, 0.9))

    expect(outcome('Já consegui o montador aqui')).to have_attributes(apply: false, skip_reason: 'fechado_sem_desistencia')
  end

  it 'calls Caio when the AI cannot answer' do
    allow(classifier).to receive(:closed_exit_decision).and_raise(classifier_class::Error, 'HTTP 500')

    expect(outcome('Desisti da mudança')).to have_attributes(apply: true, category: 'reclamacao')
    expect(outcome('Desisti da mudança', llm: false)).to have_attributes(apply: true, category: 'reclamacao')
  end

  describe 'a voice note' do
    def voice(spoken, labels: ['clientes-fechados'])
      message = create(:message, account: account, inbox: conversation.inbox, conversation: conversation,
                                 sender: conversation.contact, message_type: :incoming, content: '[audio]')
      described_class.new(message, classifier: classifier, labels: labels).closed_voice_outcome(spoken)
    end

    it 'calls Caio when the client gives up or changes the date by voice' do
      allow(classifier).to receive(:closed_exit_decision).and_return(answer(true, 0.95))

      expect(voice('Oi, então, a gente desistiu da mudança')).to have_attributes(apply: true, category: 'reclamacao')
      expect(voice('Vou precisar mudar a data da coleta')).to have_attributes(apply: true, category: 'remarcacao')
    end

    it 'leaves daily talk and clients who did not close alone' do
      expect(classifier).not_to receive(:closed_exit_decision)

      expect(voice('Bom dia, o caminhão chega que horas?')).to have_attributes(skip_reason: 'audio_sem_desistencia')
      expect(voice('Desisti da mudança', labels: ['orcamento-feito'])).to have_attributes(skip_reason: 'nao_esta_fechado')
    end
  end

  it 'calls Caio when the client changes the day, the address or the list' do
    allow(classifier).to receive(:closed_exit_decision).and_return(answer(true, 0.95))

    ['Vou precisar adiar', 'Dá pra ser dia 10 em vez do dia 5?', 'Só recebo a chave dia 15, tem que ser depois'].each do |text|
      expect(outcome(text)).to have_attributes(apply: true, category: 'remarcacao'), text
    end
    ['Mudou meu endereço de entrega', 'Posso colocar mais uma geladeira?'].each do |text|
      expect(outcome(text)).to have_attributes(apply: true, category: 'contrato'), text
    end
  end

  it 'waits for the answer to a question and calls Caio when nobody gives it' do
    allow(classifier).to receive(:call).and_return(classifier_class::Decision.new(needs_human: false, confidence: 0.9, reason: 'x', category: 'ia'))

    expect(outcome('Que horas o caminhão chega amanhã?')).to have_attributes(apply: false, wait_for_reply: true)
    expect(outcome('Combinado, obrigada')).to have_attributes(apply: false, wait_for_reply: false)
  end

  describe 'something told that is not a question' do
    def unanswered(text, labels: ['clientes-fechados'])
      message = create(:message, account: account, inbox: conversation.inbox, conversation: conversation,
                                 sender: conversation.contact, message_type: :incoming, content: text)
      described_class.new(message, classifier: classifier, labels: labels).unanswered_outcome(30)
    end

    it 'waits for the team before calling anybody' do
      ['Está faltando uma caixa da mudança', 'A entrega agora é em outro apartamento'].each do |text|
        expect(outcome(text)).to have_attributes(apply: false, wait_for_reply: true), text
      end
      ['Obrigada por tudo!', 'Pronto!!!', '🗑️ [ Mensagem deletada ]', 'WhatsApp Call'].each do |text|
        expect(outcome(text)).to have_attributes(apply: false, wait_for_reply: false), text
      end
    end

    it 'calls Caio when nobody answered and the AI sees a problem, a change or a request' do
      allow(classifier).to receive(:closed_unanswered_decision).and_return(answer(true, 0.97))

      expect(unanswered('Está faltando uma caixa da mudança', labels: ['finalizados']))
        .to have_attributes(apply: true, category: 'sem_resposta', source: 'ia', detail: 'Sem resposta há 30 minutos: motivo')
    end

    it 'stays quiet when nobody has to see it, and calls Caio when the AI is down' do
      allow(classifier).to receive(:closed_unanswered_decision).and_return(answer(false, 0.9))
      expect(unanswered('Já separei todas as caixas aqui')).to have_attributes(apply: false, skip_reason: 'fechado_sem_necessidade')

      allow(classifier).to receive(:closed_unanswered_decision).and_raise(classifier_class::Error, 'HTTP 500')
      expect(unanswered('Já separei todas as caixas aqui')).to have_attributes(apply: true, category: 'sem_resposta')
    end

    it 'does not ask the AI about a question nobody answered' do
      expect(classifier).not_to receive(:closed_unanswered_decision)

      expect(unanswered('Que horas o caminhão chega amanhã?')).to have_attributes(apply: true, category: 'sem_resposta', source: 'tempo')
    end
  end

  it 'treats who gives up while the contract is being made as a closed client' do
    allow(classifier).to receive(:closed_exit_decision).and_return(answer(true, 0.95))

    expect(outcome('Desisti da mudança', labels: ['emitir-contrato'])).to have_attributes(apply: true, category: 'reclamacao')
  end

  it 'does not spend the AI on a plain thanks nor change the rule before the client closes' do
    expect(classifier).not_to receive(:closed_exit_decision)

    expect(outcome('Ok, obrigada')).to have_attributes(apply: false)
    expect(outcome('Desisti da mudança', labels: ['orcamento-feito'])).to have_attributes(apply: false)
  end
end
