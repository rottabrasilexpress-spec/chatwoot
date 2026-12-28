require 'rails_helper'

RSpec.describe Rotta::AutomaticLabels::Processor do
  let(:account) { create(:account, rotta_automatic_labels: settings) }
  let(:inbox) { create(:inbox, account: account) }
  let(:conversation) { create(:conversation, account: account, inbox: inbox) }
  let(:settings) { { first_contact: true, kelvin: true, caio_attention: true } }

  before do
    %w[primeiro-contato kelvin caio-atencao orcamento-feito orcamento-15-dias].each do |title|
      create(:label, account: account, title: title)
    end
  end

  it 'leaves a requested revision to the assistant and adds KELVIN only with the new pre-quote' do
    conversation.update_labels(['orcamento-15-dias'])
    create_received_quote
    message = create(:message, account: account, inbox: inbox, conversation: conversation, sender: conversation.contact,
                               message_type: :incoming, content_type: :text,
                               content: 'Retifica esse orçamento por favor, com equipe de ajudantes na carga e descarga.')
    expect(Rotta::AutomaticLabels::HumanNeedClassifier).not_to receive(:new)

    Rotta::AutomaticLabelsJob.new.perform(message.id)

    expect(conversation.reload.label_list).to match_array(['orcamento-15-dias'])
    expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:budget_revision"))
      .to have_attributes(status: 'skipped', metadata: include('reason' => 'aguarda_pre_orcamento'))
    expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:caio_attention"))
      .to have_attributes(status: 'skipped', metadata: include('reason' => 'reajuste_com_a_ia'))

    pre_quote = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                                 content_type: :text,
                                 content: "PRÉ-ORÇAMENTO
Origem: São Paulo
Destino: Curitiba
Inventário: cama
Equipe: 2 ajudantes")
    described_class.new(pre_quote).perform

    expect(conversation.reload.label_list).to match_array(%w[orcamento-15-dias kelvin])
  end

  it 'still calls Caio when the client haggles over the quote' do
    conversation.update_labels(['orcamento-15-dias'])
    create_prior_inbound_message
    create_received_quote
    message = create(:message, account: account, inbox: inbox, conversation: conversation, sender: conversation.contact,
                               message_type: :incoming, content_type: :text, content: 'Refaz o orçamento com desconto?')

    Rotta::AutomaticLabelsJob.new.perform(message.id)

    expect(conversation.reload.label_list).to match_array(%w[orcamento-15-dias caio-atencao])
  end

  it 'does not treat an initial pricing question as a revision' do
    conversation.update_labels(['primeiro-contato'])
    message = create(:message, account: account, inbox: inbox, conversation: conversation, sender: conversation.contact,
                               message_type: :incoming, content_type: :text, content: 'Quanto fica com dois ajudantes?')

    Rotta::AutomaticLabelsJob.new.perform(message.id)

    expect(conversation.reload.label_list).to match_array(['primeiro-contato'])
  end

  def create_prior_inbound_message
    create(:message, account: account, inbox: inbox, conversation: conversation, sender: conversation.contact,
                     message_type: :incoming, content_type: :text, content: 'Mensagem anterior')
  end

  def create_received_quote(status: :delivered, created_at: 10.minutes.ago, content: "ORÇAMENTO FINAL - ROTTA\nValor: R$ 3.000,00")
    create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                     content_type: :text, status: status, content: content, created_at: created_at)
  end

  it 'applies Primeiro contato only on the first inbound message' do
    message = create(:message, account: account, inbox: inbox, conversation: conversation, sender: conversation.contact,
                               message_type: :incoming, content_type: :text, content: 'Olá')
    conversation.reload
    message.reload

    described_class.new(message).perform
    expect(conversation.reload.label_list).to include('primeiro-contato')

    second = create(:message, account: account, inbox: inbox, conversation: conversation, sender: conversation.contact,
                              message_type: :incoming, content_type: :text, content: 'Mais uma mensagem')
    described_class.new(second).perform
    expect(conversation.reload.label_list.count('primeiro-contato')).to eq(1)
  end

  it 'does not reapply Primeiro contato in a later conversation with the same contact' do
    prior = create(:message, account: account, inbox: inbox, conversation: conversation, sender: conversation.contact,
                             message_type: :incoming, content_type: :text, content: 'Contato anterior')
    conversation.reload
    prior.reload
    described_class.new(prior).perform
    conversation.update_labels([])
    next_conversation = create(:conversation, account: account, inbox: inbox, contact: conversation.contact)
    message = create(:message, account: account, inbox: inbox, conversation: next_conversation,
                               sender: conversation.contact, message_type: :incoming,
                               content_type: :text, content: 'Nova conversa')
    message.reload

    described_class.new(message).perform

    expect(next_conversation.reload.label_list).to be_empty
  end

  it 'adds KELVIN before removing Primeiro contato for a complete pre-budget block' do
    conversation.update_labels(['primeiro-contato'])
    content = <<~TEXT
      PRÉ-ORÇAMENTO
      ORIGEM: São Paulo
      DESTINO: Curitiba
      INVENTÁRIO: cama e geladeira
      EQUIPE: 4 AJUDANTES para CARGA e DESCARGA
      SERVIÇOS: MONTAGEM
      PAGAMENTO: 60% na coleta e 40% na entrega
    TEXT
    message = create(:message, account: account, inbox: inbox, conversation: conversation,
                               message_type: :outgoing, content_type: :text, content: content)

    described_class.new(message).perform

    expect(conversation.reload.label_list).to include('kelvin')
    expect(conversation.label_list).not_to include('primeiro-contato')
  end

  describe 'Caio Atenção' do
    def incoming(content, target = conversation)
      create(:message, account: account, inbox: inbox, conversation: target, sender: target.contact,
                       message_type: :incoming, content_type: :text, content: content)
    end

    before do
      allow(Rotta::AutomaticLabels::HumanNeedClassifier).to receive(:available?).and_return(false)
      create(:label, account: account, title: 'arquivado')
    end

    it 'applies the label when the client wants to close after the quote and records why' do
      create_prior_inbound_message
      create_received_quote
      message = incoming('Quero fechar a mudança com vocês')

      2.times { described_class.new(message).perform }

      conversation.reload
      expect(conversation.label_list.count('caio-atencao')).to eq(1)
      info = conversation.additional_attributes['rotta_caio_attention']
      expect(info).to include('category' => 'quer_fechar', 'source' => 'regra', 'message_id' => message.id,
                              'recovered_from_archive' => false)
      expect(info['reason']).to be_present
      expect(account.rotta_automatic_label_logs.where(event_key: "#{message.id}:caio_attention").count).to eq(1)
    end

    it 'leaves a client before the quote to Kelvin' do
      create_prior_inbound_message
      message = incoming('Quero fechar a mudança com vocês, como pago o sinal?')

      described_class.new(message).perform

      expect(conversation.reload.label_list).not_to include('caio-atencao')
      expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:caio_attention").metadata)
        .to include('reason' => Rotta::AutomaticLabels::CaioDecision::KELVIN_TRACK)
    end

    it 'keeps Caio for a client at a quote stage, even when the quote is not among the messages' do
      conversation.update_labels(['orcamento-15-dias'])
      create_prior_inbound_message
      message = incoming('me manda o contrato pra mim pagar já os 20porcento')

      described_class.new(message).perform

      expect(conversation.reload.label_list).to include('caio-atencao')
    end

    it 'leaves a recalculation with KELVIN to Kelvin, even when nobody answers' do
      conversation.update_labels(%w[orcamento-15-dias kelvin])
      create_prior_inbound_message
      create_received_quote
      message = incoming('Fechado, e aquilo que falamos ontem?')

      expect { described_class.new(message).perform }.not_to have_enqueued_job(Rotta::CaioAttentionReplyCheckJob)
      described_class.new(message).check_unanswered

      expect(conversation.reload.label_list).not_to include('caio-atencao')
      expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:caio_unanswered").metadata)
        .to include('reason' => Rotta::AutomaticLabels::CaioDecision::KELVIN_TRACK)
    end

    it 'calls Caio for a client with KELVIN who has the quote and wants to close' do
      classifier = Rotta::AutomaticLabels::HumanNeedClassifier
      closing = classifier::ClosedExitDecision.new(alert: true, confidence: 0.95, reason: 'quer fechar')
      allow(classifier).to receive(:available?).and_return(true)
      allow(classifier).to receive(:new).and_return(instance_double(classifier, closing_decision: closing))
      conversation.update_labels(%w[orcamento-15-dias kelvin])
      create_prior_inbound_message
      create_received_quote

      described_class.new(incoming('Quero fechar, manda o contrato')).perform

      expect(conversation.reload.label_list).to include('caio-atencao', 'kelvin')
    end

    it 'does not apply for a refusal after the quote' do
      create_prior_inbound_message
      create_received_quote
      message = incoming('Já fechamos com outra empresa, obrigado')

      described_class.new(message).perform

      expect(conversation.reload.label_list).not_to include('caio-atencao')
    end

    it 'recovers an archived client who comes back after the quote and marks it' do
      create_received_quote
      conversation.update_labels(['arquivado'])
      conversation.reload
      message = incoming('Oi, voltei, quero fechar a mudança')

      described_class.new(message).perform

      conversation.reload
      expect(conversation.label_list).to include('caio-atencao')
      expect(conversation.label_list).not_to include('arquivado')
      expect(conversation.additional_attributes['rotta_caio_attention']).to include('recovered_from_archive' => true,
                                                                                    'phase' => 'post_quote')
    end

    it 'leaves an archived client who only thanks in the archive' do
      conversation.update_labels(['arquivado'])
      conversation.reload
      message = incoming('Ok, obrigado')

      described_class.new(message).perform

      expect(conversation.reload.label_list).to contain_exactly('arquivado')
    end

    describe 'archived before the quote' do
      let(:ai) { instance_double(Rotta::AutomaticLabels::HumanNeedClassifier) }

      def ai_says(action)
        allow(Rotta::AutomaticLabels::HumanNeedClassifier).to receive_messages(available?: true, new: ai)
        allow(ai).to receive(:archived_decision).and_return(
          Rotta::AutomaticLabels::HumanNeedClassifier::ArchivedDecision.new(action: action, confidence: 0.9, reason: 'motivo')
        )
      end

      def archive_from(stage)
        create_prior_inbound_message
        conversation.update_labels([stage])
        conversation.update_labels(['arquivado'])
        conversation.reload
      end

      it 'sends a client archived in the contact trail back to the assistant' do
        archive_from('primeiro-contato')
        ai_says('trilha')
        expect(conversation.additional_attributes['rotta_archived_previous_labels']).to eq(['primeiro-contato'])
        message = incoming('Bom dia, desculpa a demora, ainda preciso fazer a mudança')

        expect { described_class.new(message).perform }
          .to have_enqueued_job(Rotta::ArchiveResumeJob).with(message.id)

        conversation.reload
        expect(conversation.label_list).to contain_exactly('primeiro-contato')
        expect(conversation.status).to eq('open')
        expect(conversation.additional_attributes['rotta_archive_resume']).to include('stage' => 'primeiro-contato',
                                                                                      'trail' => 'contato',
                                                                                      'message_id' => message.id)
        expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:archive_resume"))
          .to have_attributes(status: 'applied')
        expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:caio_attention")).to be_nil
      end

      it 'has the assistant answer a greeting inside the archive' do
        archive_from('kelvin')
        ai_says('responder')
        message = incoming('Bom dia')

        expect { described_class.new(message).perform }
          .to have_enqueued_job(Rotta::ArchiveResumeJob).with(message.id)

        expect(conversation.reload.label_list).to contain_exactly('arquivado')
        expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:archive_reply")).to have_attributes(status: 'applied')
        expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:caio_attention")).to be_nil
      end

      # The archive keeps only its own label: Primeiro contato would not stay.
      it 'answers the very first message of a client who is already archived' do
        conversation.update_labels(['arquivado'])
        conversation.reload
        ai_says('responder')
        message = incoming('Boa tarde')

        expect { described_class.new(message).perform }.to have_enqueued_job(Rotta::ArchiveResumeJob).with(message.id)

        expect(conversation.reload.label_list).to contain_exactly('arquivado')
        expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:first_contact"))
          .to have_attributes(status: 'skipped', metadata: include('reason' => 'arquivado'))
      end

      # Another company's robot would talk to the assistant with nobody looking.
      it 'stops the assistant and shows the client to the team when the talk gets too long' do
        archive_from('primeiro-contato')
        pause = instance_double(RottaAiStatus::PauseClient, set: { state: 'blocked', applied: true })
        allow(RottaAiStatus::PauseClient).to receive(:new).and_return(pause)
        allow(RottaAiStatus::RemoteJid).to receive(:for).and_return('5511900000000@s.whatsapp.net')
        create_list(:message, described_class::ARCHIVE_TALK_LIMIT, account: account, inbox: inbox, conversation: conversation,
                                                                   message_type: :outgoing, content_type: :text, content: 'Oi! Como posso ajudar?')
        message = incoming('Bem-vindo ao nosso atendimento')

        described_class.new(message).perform

        expect(conversation.reload.label_list).to contain_exactly('primeiro-contato')
        expect(pause).to have_received(:set).with(hash_including(state: 'blocked'))
        expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:archive_long_talk")).to have_attributes(status: 'applied')
      end

      it 'puts a client nobody answered back in his trail' do
        archive_from('segundo-contato')
        ai_says('responder')
        message = incoming('Bom dia')
        described_class.new(message).perform

        described_class.new(message).check_unanswered

        expect(conversation.reload.label_list).to contain_exactly('primeiro-contato')
      end

      it 'leaves the archive for KELVIN when the pre-quote goes out' do
        archive_from('primeiro-contato')
        message = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                                   content_type: :text, status: :delivered,
                                   content: "PRÉ-ORÇAMENTO\nOrigem: São Paulo\nDestino: Curitiba\nInventário: cama")

        described_class.new(message).perform

        expect(conversation.reload.label_list).to contain_exactly('kelvin')
      end

      it 'keeps the archive when the client only thanks' do
        archive_from('segundo-contato')
        message = incoming('Obrigado')

        expect { described_class.new(message).perform }.not_to have_enqueued_job(Rotta::ArchiveResumeJob)

        expect(conversation.reload.label_list).to contain_exactly('arquivado')
        expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:archive_resume"))
          .to have_attributes(status: 'skipped')
      end

      it 'never calls Caio before the quote, even when the client wants to close' do
        archive_from('terceiro-contato')
        ai_says('trilha')
        message = incoming('Quero fechar a mudança, como faço o pagamento?')

        described_class.new(message).perform

        expect(conversation.reload.label_list).to contain_exactly('primeiro-contato')
      end

      it 'calls Caio and has n8n answer a client with the quote who wants to close' do
        create_received_quote(created_at: 2.days.ago)
        archive_from('orcamento-feito')
        ai_says('trilha')
        message = incoming('Quero fechar a mudança, como faço o pagamento?')
        described_class.new(message).perform
        client = instance_double(RottaAiStatus::ResumeClient)
        allow(RottaAiStatus::ResumeClient).to receive(:new).and_return(client)
        allow(RottaAiStatus::RemoteJid).to receive(:for).and_return('5511991234567@s.whatsapp.net')

        expect(conversation.reload.label_list).to include('caio-atencao')
        expect(client).to receive(:resume).once.and_return('ok' => true, 'status' => 'resumed')
        2.times { described_class.new(message).dispatch_archive_resume }

        expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:archive_resume_dispatch"))
          .to have_attributes(status: 'applied')
      end

      it 'does not ask again when the assistant is already on' do
        archive_from('primeiro-contato')
        ai_says('responder')
        message = incoming('Bom dia')
        described_class.new(message).perform
        allow(RottaAiStatus::RemoteJid).to receive(:for).and_return('5511991234567@s.whatsapp.net')
        allow(RottaAiStatus::Client).to receive(:new)
          .and_return(instance_double(RottaAiStatus::Client, statuses_for: { '5511991234567@s.whatsapp.net' => 'active' }))

        expect(RottaAiStatus::ResumeClient).not_to receive(:new)
        described_class.new(message).dispatch_archive_resume
      end

      it 'keeps the assistant off for a closed client who goes to Caio' do
        archive_from('clientes-fechados')
        message = incoming('Bom dia, o caminhão chega que horas?')

        expect { described_class.new(message).perform }.not_to have_enqueued_job(Rotta::ArchiveResumeJob)

        expect(conversation.reload.label_list).to include('caio-atencao')
        expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:archive_ai_on")).to be_nil
      end

      it 'sends a client back to the quote he got, without Caio' do
        create_received_quote(created_at: 2.days.ago)
        archive_from('orcamento-tentativa-2')
        message = incoming('Consigo mudar a data da mudança?')

        expect { described_class.new(message).perform }
          .to have_enqueued_job(Rotta::ArchiveResumeJob).with(message.id)

        conversation.reload
        expect(conversation.label_list).to contain_exactly('orcamento-feito')
        expect(conversation.additional_attributes['rotta_archive_resume']).to include('stage' => 'orcamento-feito', 'trail' => 'orcamento')
        expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:caio_attention")).to be_nil
      end

      it 'reads the stage from the label activity of older archives' do
        create_prior_inbound_message
        conversation.update_labels(['arquivado'])
        conversation.update!(additional_attributes: conversation.additional_attributes.except('rotta_archived_previous_labels'))
        create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :activity,
                         content: 'Kelvin adicionou ultimo-contato', created_at: 2.days.ago)
        conversation.reload
        ai_says('trilha')

        described_class.new(incoming('Oi, desculpa a demora')).perform

        expect(conversation.reload.additional_attributes['rotta_archive_resume']).to include('trail' => 'contato')
      end

      it 'asks the assistant in n8n to answer what the client wrote' do
        archive_from('primeiro-contato')
        conversation.contact.update!(phone_number: '+5511991234567')
        message = incoming('Bom dia')
        described_class.new(message).perform
        incoming('Ainda preciso da mudança')
        client = instance_double(RottaAiStatus::ResumeClient)
        allow(RottaAiStatus::ResumeClient).to receive(:new).and_return(client)
        allow(RottaAiStatus::RemoteJid).to receive(:for).and_return('5511991234567@s.whatsapp.net')

        expect(client).to receive(:resume).with(conversation_id: conversation.display_id,
                                                remote_jid: '5511991234567@s.whatsapp.net',
                                                text: "Bom dia\nAinda preciso da mudança")
                                          .and_return('ok' => true, 'status' => 'resumed')
        2.times { described_class.new(message).dispatch_archive_resume }

        expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:archive_resume_dispatch"))
          .to have_attributes(status: 'applied')
      end

      it 'does not resume when someone already answered' do
        archive_from('primeiro-contato')
        message = incoming('Bom dia')
        described_class.new(message).perform
        create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                         content_type: :text, status: :sent, content: 'Bom dia! Como posso ajudar?',
                         created_at: message.created_at + 5.seconds)

        expect(RottaAiStatus::ResumeClient).not_to receive(:new)
        described_class.new(message).dispatch_archive_resume

        expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:archive_resume_dispatch"))
          .to have_attributes(status: 'skipped')
      end
    end

    it 'never removes the label it finds' do
      conversation.update_labels(['caio-atencao'])
      message = incoming('Ok, obrigado')

      described_class.new(message).perform

      expect(conversation.reload.label_list).to include('caio-atencao')
      expect(account.rotta_automatic_label_logs.find_by(event_key: "#{message.id}:caio_attention"))
        .to have_attributes(status: 'no_op')
    end

    it 'waits for an answer to a question after the quote and calls Caio when nobody replied' do
      create_prior_inbound_message
      create_received_quote
      message = incoming('E aquilo que falamos ontem?')

      expect { described_class.new(message).perform }.to have_enqueued_job(Rotta::CaioAttentionReplyCheckJob).with(message.id)
      expect(conversation.reload.label_list).not_to include('caio-atencao')

      described_class.new(message).check_unanswered

      conversation.reload
      expect(conversation.label_list).to include('caio-atencao')
      expect(conversation.additional_attributes['rotta_caio_attention']).to include('category' => 'sem_resposta',
                                                                                    'source' => 'tempo')
    end

    it 'does not call Caio when the question was answered' do
      create_prior_inbound_message
      create_received_quote
      message = incoming('E aquilo que falamos ontem?')
      create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                       content_type: :text, status: :sent, content: 'É um caminhão baú.', created_at: message.created_at + 1.minute)

      described_class.new(message).check_unanswered

      expect(conversation.reload.label_list).not_to include('caio-atencao')
    end

    it 'judges a client audio by the assistant answer instead of transcribing it' do
      create_prior_inbound_message
      create_received_quote
      audio = incoming('[audio]')
      audio.attachments.create!(account_id: account.id, file_type: :audio,
                                file: { io: StringIO.new('ogg'), filename: 'audio.ogg', content_type: 'audio/ogg' })
      expect(Rotta::OpenRouterTranscriber).not_to receive(:new)

      described_class.new(audio.reload).perform
      expect(account.rotta_automatic_label_logs.find_by(event_key: "#{audio.id}:caio_attention").metadata)
        .to include('reason' => Rotta::AutomaticLabels::CaioDecision::AUDIO_PENDING)

      reply = create(:message, account: account, inbox: inbox, conversation: conversation, message_type: :outgoing,
                               content_type: :text, status: :sent, created_at: audio.created_at + 1.minute,
                               content: 'Que ótimo que quer fechar! Vou te passar os dados do sinal.')
      expect { described_class.new(reply).perform }.to have_enqueued_job(Rotta::CaioAudioReviewJob).with(audio.id)

      classifier = instance_double(Rotta::AutomaticLabels::HumanNeedClassifier)
      allow(Rotta::AutomaticLabels::HumanNeedClassifier).to receive(:available?).and_return(true)
      allow(Rotta::AutomaticLabels::HumanNeedClassifier).to receive(:new).and_return(classifier)
      decision = Rotta::AutomaticLabels::HumanNeedClassifier::Decision.new(needs_human: true, confidence: 0.9,
                                                                         category: 'quer_fechar', reason: 'Quer fechar')
      allow(classifier).to receive(:call).with(hash_including(assistant_reply: include('quer fechar'))).and_return(decision)

      described_class.new(audio).review_audio

      expect(conversation.reload.label_list).to include('caio-atencao')
      expect(conversation.additional_attributes['rotta_caio_attention']).to include('category' => 'quer_fechar',
                                                                                    'source' => 'ia')
    end
  end

  describe 'refusal archive' do
    before { allow(Rotta::AutomaticLabels::HumanNeedClassifier).to receive(:available?).and_return(false) }

    def refusal(content = 'Já fechei com outra empresa, obrigado')
      create(:message, account: account, inbox: inbox, conversation: conversation, sender: conversation.contact,
                       message_type: :incoming, content_type: :text, content: content)
    end

    it 'has a refusal read again a little later' do
      message = refusal

      expect { described_class.new(message).perform }
        .to have_enqueued_job(Rotta::RejectionArchiveJob).with(message.id)
    end

    it 'has every voice note read again, before its file is synced too' do
      message = refusal('[AudioMessage]')

      expect { described_class.new(message).perform }
        .to have_enqueued_job(Rotta::RejectionArchiveJob).with(message.id)
    end

    it 'does not schedule anything for a message that is not a refusal' do
      expect { described_class.new(refusal('Não vou precisar de ajudante')).perform }
        .not_to have_enqueued_job(Rotta::RejectionArchiveJob)
    end

    it 'stays off when the automation is disabled' do
      account.update!(rotta_automatic_labels: settings.merge(rejection_archive: false))

      expect { described_class.new(refusal).perform }.not_to have_enqueued_job(Rotta::RejectionArchiveJob)
    end
  end

  it 'does nothing while every automation is disabled' do
    account.update!(rotta_automatic_labels: {})
    message = create(:message, account: account, inbox: inbox, conversation: conversation,
                               message_type: :incoming, content_type: :text, content: 'Olá')

    described_class.new(message).perform

    expect(conversation.reload.label_list).to be_empty
    expect(account.rotta_automatic_label_logs).to be_empty
  end
end
