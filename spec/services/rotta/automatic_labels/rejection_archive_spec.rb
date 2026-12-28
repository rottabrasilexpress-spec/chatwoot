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

  def decide(rejection: true, confidence: 0.95, kind: 'fechou_com_outra', doubt: false)
    allow(classifier).to receive(:rejection_decision)
      .and_return(decision_class.new(rejection: rejection, confidence: confidence, kind: kind, reason: 'teste', doubt: doubt))
    allow(classifier).to receive(:postponed_decision)
      .and_return(Rotta::AutomaticLabels::HumanNeedClassifier::PostponedDecision.new(later: false, confidence: 0.9))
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

  it 'reads the refusal again later when the AI is down, and gives up after hours' do
    allow(classifier).to receive(:rejection_decision).and_raise(Rotta::AutomaticLabels::HumanNeedClassifier::Error, 'fora do ar')
    message = incoming('Já fechei com outra empresa')

    expect { run(message) }.to have_enqueued_job(Rotta::RejectionArchiveJob).with(message.id)
    expect(log(message)).to be_nil

    message.update!(created_at: 7.hours.ago)
    run(message)
    expect(log(message).metadata).to include('reason' => 'ia_indisponivel')
  end

  it 'keeps the conversation when the AI is not sure enough' do
    decide(confidence: 0.7)
    message = incoming('Não preciso mais, obrigado')

    run(message)

    expect(conversation.reload).not_to be_rotta_archived
  end

  # Bruno (26/12/2026): a verb no list had, then a sticker.
  it 'archives a refusal the patterns do not foresee, even with a sticker after it' do
    decide
    message = incoming('Já deixei apalavrado com outra transportadora', created_at: 20.seconds.ago)
    incoming('[sticker]')

    run(message)

    expect(conversation.reload).to be_rotta_archived
  end

  it 'reads a refusal broken into pieces' do
    expect(classifier).to receive(:rejection_decision).with(hash_including(last_message: 'Obrigada. Não vou pré / Precisar'))
                                                      .and_return(decision_class.new(rejection: true, confidence: 0.95, kind: 'nao_precisa_mais'))
    incoming('Obrigada. Não vou pré', created_at: 10.seconds.ago)
    message = incoming('Precisar')

    run(message)

    expect(conversation.reload).to be_rotta_archived
  end

  it 'asks once when the message may not be a refusal and nobody answered' do
    decide(rejection: false, doubt: true)
    message = incoming('Era só um orçamento, obrigado')

    expect { run(message) }.to have_enqueued_job(Rotta::RejectionArchiveJob).with(message.id)
    expect(log(message)).to be_nil

    travel_to(5.minutes.from_now) { run(message) }

    question = conversation.reload.messages.outgoing.last
    expect(question.content).to eq(described_class::QUESTION)
    expect(conversation).not_to be_rotta_archived
    expect(described_class.candidate?(incoming('Pode', created_at: 6.minutes.from_now))).to be(true)
  end

  it 'does not ask when the assistant already answered' do
    decide(rejection: false, doubt: true)
    message = incoming('Era só um orçamento, obrigado', created_at: 5.minutes.ago)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing, content_type: :text,
                     content: 'Combinado!', content_attributes: { 'uazapi_was_sent_by_api' => true })

    run(message)

    expect(log(message).metadata).to include('reason' => 'duvida_ja_respondida')
    expect(conversation.messages.outgoing.last.content).to eq('Combinado!')
  end

  it 'never asks the AI about a message without any sign of a refusal' do
    expect(classifier).not_to receive(:rejection_decision)
    message = incoming('Obrigada!')

    run(message)

    expect(log(message).metadata).to include('reason' => 'sem_recusa')
  end

  it 'archives a client in Caio Atenção who asks to close, taking every label off' do
    decide(kind: 'sem_interesse')
    conversation.update_labels(%w[orcamento-feito caio-atencao])
    message = incoming('Bom dia, podemos estar encerrando')

    run(message)

    conversation.reload
    expect(conversation).to be_rotta_archived
    expect(conversation.label_list).to eq(['arquivado'])
    expect(log(message)).to have_attributes(status: 'applied')
  end

  it 'leaves a closed client to a person' do
    expect(classifier).not_to receive(:rejection_decision)
    create(:label, account: account, title: 'clientes-fechados')
    conversation.update_labels(%w[clientes-fechados])
    message = incoming('Desisti da mudança')

    run(message)

    expect(conversation.reload.label_list).to include('clientes-fechados')
    expect(log(message).metadata).to include('reason' => 'etiqueta_de_atendimento')
  end

  it 'waits when the client went on writing' do
    expect(classifier).not_to receive(:rejection_decision)
    message = incoming('Já fechei com outra empresa', created_at: 20.seconds.ago)
    incoming('Mas qual seria o valor sem a montagem?')

    run(message)

    expect(log(message).metadata).to include('reason' => 'cliente_continuou')
  end

  it 'does not take a reaction after the refusal for the client going on' do
    decide(kind: 'desistiu')
    message = incoming('Desisti da mudança', created_at: 20.seconds.ago)
    incoming("> Tudo bem, obrigado pela atenção!\n**Reply:** 👍 Reagiu a uma mensagem")

    run(message)

    expect(conversation.reload).to be_rotta_archived
  end

  it 'archives without a second goodbye when the assistant answered first' do
    decide(kind: 'desistiu')
    message = incoming('Desisti da mudança', created_at: 20.seconds.ago)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                     content_type: :text, content: 'Tudo bem, obrigado pela atenção!',
                     content_attributes: { 'uazapi_was_sent_by_api' => true })

    run(message)

    conversation.reload
    expect(conversation).to be_rotta_archived
    expect(conversation.messages.select { |m| m.additional_attributes.to_h['rotta_rejection_farewell'] }).to be_empty
    expect(log(message).metadata).to include('despedida' => 'resposta_da_assistente')
  end

  it 'lets the AI read the new offer of a person before deciding' do
    expect(classifier).to receive(:rejection_decision)
      .with(hash_including(later_messages: ['empresa: Poxa, posso te ajudar com outro valor?']))
      .and_return(decision_class.new(rejection: false, confidence: 0.9))
    message = incoming('Desisti da mudança', created_at: 16.minutes.ago)
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                     content_type: :text, content: 'Poxa, posso te ajudar com outro valor?',
                     content_attributes: { 'uazapi_track_source' => 'chatwoot-human' })

    run(message)

    expect(conversation.reload).not_to be_rotta_archived
  end

  describe 'voice note' do
    # As the UAZAPI media sync leaves it: the file attached, the placeholder gone.
    def audio(created_at: Time.current)
      message = incoming('[AudioMessage]', created_at: created_at)
      message.attachments.create!(account_id: account.id, file_type: :audio,
                                  file: { io: StringIO.new('ogg'), filename: 'uazapi-3EB0', content_type: 'audio/ogg; codecs=opus' })
      message.update_columns(content: nil)
      message.reload
    end

    def transcribe(text)
      transcriber = instance_double(Rotta::OpenRouterTranscriber)
      allow(Rotta::OpenRouterTranscriber).to receive(:new).and_return(transcriber)
      allow(transcriber).to receive(:transcribe).with(hash_including(filename: 'uazapi-3EB0.ogg')).and_return(text)
    end

    it 'archives a client who refuses in a voice note, read by the AI' do
      transcribe('Oi, boa tarde. Olha, eu conversei aqui em casa e a gente resolveu não fazer mais a mudança, tá? Obrigado.')
      expect(classifier).to receive(:rejection_decision)
        .with(hash_including(last_message: start_with(described_class::AUDIO_NOTE)))
        .and_return(decision_class.new(rejection: true, confidence: 0.95, kind: 'desistiu', reason: 'Desistiu'))
      message = audio

      run(message)

      expect(conversation.reload).to be_rotta_archived
      expect(log(message).metadata).to include('midia' => 'audio', 'tipo' => 'desistiu')
    end

    it 'looks again while the file of the voice note is not synced' do
      message = incoming('[AudioMessage]')

      expect { run(message) }.to have_enqueued_job(Rotta::RejectionArchiveJob).with(message.id)
      expect(log(message)).to be_nil
    end

    it 'gives up on a voice note whose file never came' do
      message = incoming('[AudioMessage]', created_at: 5.minutes.ago)

      run(message)

      expect(log(message).metadata).to include('reason' => 'audio_sem_arquivo')
    end

    it 'keeps the conversation when the AI reads no refusal in the voice note' do
      transcribe('Bom dia! Consegue fazer no dia 10 em vez do dia 12?')
      decide(rejection: false, confidence: 0.9)
      message = audio

      run(message)

      expect(conversation.reload).not_to be_rotta_archived
      expect(log(message).metadata).to include('reason' => 'ia_nao_confirmou')
    end
  end

  it 'gives a person who wrote recently time to answer, then archives' do
    decide(kind: 'sem_interesse')
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                     content_type: :text, sender: create(:user, account: account), created_at: 30.minutes.ago,
                     content: 'Conseguimos um desconto para você',
                     content_attributes: { 'uazapi_track_source' => 'chatwoot-human' })
    message = incoming('Não tenho interesse')

    expect { run(message) }.to have_enqueued_job(Rotta::RejectionArchiveJob).with(message.id)
    expect(conversation.reload).not_to be_rotta_archived

    travel_to(16.minutes.from_now) { run(message) }
    expect(conversation.reload).to be_rotta_archived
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

  # Paula (December 2026): she refused the discount in pieces and kept Caio Atenção and KELVIN.
  it 'archives a refusal of the discount sent in pieces, reading them together' do
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                     content_type: :text, created_at: 2.minutes.ago,
                     content: "Conversei com a equipe e conseguimos melhorar o seu valor 🎉\nDesconto aplicado\nR$ 1.900,00")
    conversation.update_labels(%w[orcamento-feito caio-atencao])
    incoming('Obrigada. Mas por esse valor não dá', created_at: 60.seconds.ago)
    incoming('E o que foi repassado foi 1500', created_at: 50.seconds.ago)
    incoming('Não mais', created_at: 40.seconds.ago)
    message = incoming('Mesmo assim obrigada pela atenção', created_at: 30.seconds.ago)
    expect(classifier).to receive(:rejection_decision)
      .with(hash_including(last_message: 'Obrigada. Mas por esse valor não dá / E o que foi repassado foi 1500 / Não mais / ' \
                                         'Mesmo assim obrigada pela atenção',
                           negotiation: include('Desconto aplicado')))
      .and_return(decision_class.new(rejection: true, confidence: 0.95, kind: 'preco', reason: 'Recusou o desconto'))

    run(message)

    conversation.reload
    expect(conversation).to be_rotta_archived
    expect(conversation.label_list).to eq(['arquivado'])
  end

  it 'tells the AI nothing about a negotiation the company did not answer' do
    expect(described_class.negotiation_note(incoming('Esse valor de 2,100 não'))).to be_nil
  end

  it 'uses the farewell for the kind of refusal' do
    expect(described_class.farewell_for('pediu_para_parar')).to include('pedido anotado')
    expect(described_class.farewell_for('preco')).to include('sinceridade')
    expect(described_class.farewell_for('desconhecido')).to eq(described_class::DEFAULT_FAREWELL)
  end
end
