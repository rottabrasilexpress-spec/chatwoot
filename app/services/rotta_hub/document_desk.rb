# Contract, inventory and service order made and sent from the chat. The hub
# draws the PDF, saves the freight and talks to ClickSign
# (hub-completo: api/integrations/chatwoot/documents); this side decides which
# freight and which draft the agent may touch, and keeps the trail in step.
module RottaHub
  class DocumentDesk
    class Error < StandardError; end

    TYPES = %w[contract service_order inventory].freeze
    # Answered in the request; the others run beside it (see the controller).
    QUICK = %w[review progress files move_info copy_emails cancel_info paper paper_done].freeze
    JOBS = %w[draft find_paper contract read read_file save driver preview verify send new_move undo_move clear cancel_move refund_move reactivate_move].freeze
    TIMEOUTS = { 'read' => 60, 'read_file' => 60, 'verify' => 60, 'preview' => 90, 'send' => 90, 'save' => 60, 'driver' => 60, 'cancel_move' => 60 }.freeze
    GRANT_TTL = 12.hours.to_i
    RECENT_MESSAGES = 60

    # conversation: the one the agent is in, already authorised by the controller.
    def initialize(contact, user:, conversation: nil, client: nil)
      @contact = contact
      @user = user
      @conversation = conversation
      @client = client
    end

    def run(operation, params)
      raise Error, 'Pedido desconhecido.' unless (QUICK + JOBS).include?(operation)

      send("op_#{operation}", params.to_h.with_indifferent_access)
    end

    private

    def op_review(params)
      ask('review', document(params))
    end

    # A first draft for "Fazer contrato": the client's document (when there is
    # one) goes to the hub; the values come from the conversation afterwards.
    # A document the client gave some other way comes from the agent's computer.
    def op_draft(params)
      message = params[:message_id].present? ? conversation!.messages.incoming.find(params[:message_id]) : nil
      draft_id = contract_draft(message, uploaded: params[:file].presence).create
      grant!('draft', draft_id)
      { draft_id: draft_id }
    end

    # The client's document found ahead (RottaHub::ClientPaper): its draft and
    # what was read on it, or whether there is something left to look for.
    def op_paper(params)
      paper = client_paper.ready
      asked = params[:message_id].to_i
      paper = nil if paper && asked.positive? && paper['message_ids'].exclude?(asked)
      grant!('draft', paper['draft_id']) if paper
      { paper: paper, search: paper.nil? && !asked.positive? && client_paper.search? }
    end

    def op_find_paper(_params)
      { paper: client_paper.find! }
    end

    def op_paper_done(_params)
      client_paper.settle!
      { ok: true }
    end

    def op_contract(params)
      values = contract_draft(nil).values
      ask('contract', { draft_id: draft!(params), freight_id: freight(params) || NewMove.waiting_freight_id(@contact), chat: values }.compact)
    end

    def op_read(params)
      ask('read', { draft_id: draft!(params) })
    end

    # One paper already on the freight; the hub keeps what was read.
    def op_read_file(params)
      ask('read_file', { freight_id: freight!(params), file_id: params[:file_id].to_s })
    end

    # The team's e-mails that get a copy of every signed document.
    def op_copy_emails(params)
      ask('copy_emails', { emails: Array(params[:emails]).map(&:to_s).first(4) })
    end

    # Saves on the hub what the agent changed. A client saved from a contract
    # goes to Clientes Fechados, as it did when the hub opened.
    def op_save(params)
      draft_id = params[:draft_id].present? ? draft!(params) : nil
      values = params[:values].to_h
      keep_window!(values.delete('collectionWindow')) if values.key?('collectionWindow')
      saved = ask('save', { freight_id: freight(params), draft_id: draft_id, values: values, agent: agent }.compact)
      client_paper.settle! if draft_id && @conversation
      grant!('freight', saved['freight_id'])
      ProfileKeeper.new(@contact, saved['freight_id']).keep!(values) if params[:document_type] == 'contract'
      sync!
      saved.merge('labels' => params[:document_type] == 'contract' && draft_id && @conversation ? close_client(saved['freight_id']) : nil, 'contact' => contact_data)
    end

    def op_driver(params)
      saved = ask('driver', { draft_id: draft!(params), agent: agent })
      sync!
      saved.merge('contact' => contact_data)
    end

    def op_preview(params)
      ask('preview', document(params))
    end

    def op_verify(params)
      ask('verify', document(params))
    end

    def op_send(params)
      body = document(params).merge(
        seal: params[:seal].to_s, accepted: Array(params[:accepted]).map(&:to_s).first(30), deadline_days: params[:deadline_days].to_i,
        copy_emails: Array(params[:copy_emails]).map(&:to_s).first(4), signing_order: params[:signing_order].presence, agent: agent
      ).compact
      ask('send', body)
    end

    # The trail is read again once, when the document reaches ClickSign.
    def op_progress(params)
      state = ask('progress', { freight_id: freight!(params), envelope_id: params[:envelope_id].to_s })
      return state unless state['job'] == 'completed' && Redis::Alfred.set("rotta_hub:document_synced:#{state['envelope_id']}", 1, nx: true, ex: 1.day.to_i)

      sync!
      state.merge('contact' => contact_data)
    end

    # "Novo transporte" and "Apagar e refazer" (RottaHub::NewMove).
    def op_move_info(params)
      new_move.info(trail_freight!(params))
    end

    def op_new_move(params)
      id, began = new_move.start!(trail_freight!(params), since: params[:since], new_id: params[:new_id].to_s)
      grant!('freight', id)
      sync!
      began && new_move.note("Novo transporte começado por #{agent}. O anterior continua guardado.")
      Rotta::NewMoveProfileJob.perform_later(@conversation.id) if @conversation
      { freight_id: id, contact: contact_data }
    end

    def op_undo_move(params)
      new_move.undo!(trail_freight!(params))
      sync!
      new_move.note("Novo transporte desfeito por #{agent}.")
      { contact: contact_data }
    end

    def op_clear(params)
      result = new_move.clear!(trail_freight!(params), types: Array(params[:types]).map(&:to_s) & TYPES, accept_signed: params[:accept_signed] == true)
      sync!
      new_move.note("Documentos arquivados por #{agent} para fazer de novo.") if result['archived'].to_i.positive?
      result.merge('contact' => contact_data)
    end

    # "Cliente desistiu" (RottaHub::Cancellation follows when the trail arrives).
    def op_cancel_info(params)
      freight = trail_freight!(params)
      others = Cancellation.live(Payments.freights(@contact)).any? do |item|
        item['id'] != freight['id'] && item['status'] == 'active' && ClosedLabel::MADE_STATES.include?(item.dig('docs', 'contract', 'state'))
      end
      ask('cancel_info', { freight_id: freight['id'] }).merge('another_move' => others)
    end

    def op_cancel_move(params)
      body = { freight_id: trail_freight!(params)['id'], reason: params[:reason].to_s, detail: params[:detail].to_s.first(300), money: params[:money].presence,
               received: params[:received].to_f, archive: params[:archive] != false, agent: agent }
      follow(ask('cancel_move', body))
    end

    def op_refund_move(params)
      follow(ask('refund_move', { freight_id: trail_freight!(params)['id'], day: params[:day].presence, agent: agent }))
    end

    def op_reactivate_move(params)
      follow(ask('reactivate_move', { freight_id: trail_freight!(params)['id'], agent: agent }))
    end

    def follow(result)
      sync!
      result.merge('contact' => contact_data)
    end

    def new_move
      @new_move ||= NewMove.new(@contact, conversation: @conversation, user: @user, client: @client)
    end

    def trail_freight!(params)
      id = freight!(params)
      Payments.freights(@contact).find { |item| item['id'] == id } || raise(Error, 'Atualize a conversa e tente de novo.')
    end

    # The documents the client sent in this conversation, newest first.
    def op_files(_params)
      messages = ContractDraft.with_files(conversation!.messages).limit(RECENT_MESSAGES)
      files = messages.flat_map do |message|
        ContractDraft.documents_for(message).map do |entry|
          { message_id: message.id, name: entry.name, is_pdf: entry.content_type == 'application/pdf', at: message.created_at.iso8601,
            thumb: entry.attachment.thumb_url.presence }
        end
      end
      { files: files.first(12) }
    end

    def document(params)
      type = params[:document_type].to_s
      raise Error, 'Documento desconhecido.' unless TYPES.include?(type)

      { freight_id: freight!(params), document_type: type, excluded_files: Array(params[:excluded_files]).map(&:to_s).first(30),
        contact_phone: @contact.phone_number.to_s.gsub(/\D/, '') }
    end

    def freight!(params)
      freight(params) || raise(Error, 'Frete não encontrado na trilha deste cliente.')
    end

    # Only a freight on this client's trail, or one this chat has just saved.
    def freight(params)
      id = params[:freight_id].to_s
      return if id.blank?
      return id if Array(TrailStore.value_for(@contact)&.dig('freights')).any? { |freight| freight['id'] == id } || granted?('freight', id)

      raise Error, 'Frete não encontrado na trilha deste cliente.'
    end

    def draft!(params)
      id = params[:draft_id].to_s
      return id if granted?('draft', id)

      raise Error, 'Este pedido expirou. Feche a janela e comece de novo.'
    end

    # Drafts and new freights belong to this contact only.
    def grant!(kind, id)
      Redis::Alfred.set(grant_key(kind, id), @contact.id, ex: GRANT_TTL) if id.present?
    end

    def self.grant!(contact, kind, id)
      new(contact, user: nil).send(:grant!, kind, id)
    end

    def granted?(kind, id)
      id.match?(/\A[0-9a-f-]{36}\z/i) && Redis::Alfred.get(grant_key(kind, id)).to_s == @contact.id.to_s
    end

    def grant_key(kind, id)
      "rotta_hub:document_#{kind}:#{@contact.account_id}:#{id}"
    end

    def conversation!
      @conversation || raise(Error, 'Abra esta janela pela conversa do cliente.')
    end

    def client_paper
      @client_paper ||= ClientPaper.new(conversation!, user: @user)
    end

    # The pickup window lives in the move profile: typed here, it stays there.
    def keep_window!(text)
      profile = Rotta::TypedProfile::PROFILE_KEY
      typed = { profile => { 'collection_window' => text.to_s.squish.first(300) }, Rotta::TypedProfile::INPUT_KEY => ['collection_window'] }
      @contact.with_lock do
        next if @contact.custom_attributes.to_h.dig(profile, 'collection_window').to_s.squish == typed[profile]['collection_window']

        @contact.update!(custom_attributes: Rotta::TypedProfile.merge(@contact.custom_attributes, typed))
      end
    end

    def contract_draft(message, uploaded: nil)
      ContractDraft.new(conversation: conversation!, message: message, user: @user, uploaded: uploaded)
    end

    def close_client(freight_id)
      labels = ClosedLabel.for_draft(@conversation.reload, key: "#{@conversation.id}:#{SecureRandom.uuid}", freight_id: freight_id)
      status = labels.apply!
      { status: status, contact_name: ClosedLabel.plain_name(@conversation.contact), reason: 'draft' }.merge(labels.changes)
    rescue StandardError => e
      Rails.logger.warn("[rotta_hub] closed label on the document: #{e.class}")
      nil
    end

    # The document is already saved or sent: a slow trail never undoes that.
    def sync!
      Sync.new(@contact.account).sync_contact!(@contact)
    rescue StandardError => e
      Rails.logger.warn("[rotta_hub] trail after a document: #{e.class}")
    end

    def contact_data
      @contact.reload.push_event_data
    end

    def agent
      @user&.name
    end

    def ask(action, body)
      client = @client || Client.new(timeout: TIMEOUTS.fetch(action, Client::READ_TIMEOUT_SECONDS))
      client.document(body.merge(action: action))
    end
  end
end
