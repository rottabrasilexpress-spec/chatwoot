# Dashboard actions on the hub signature trail: refresh a contact's trail,
# send a ClickSign reminder and open a pre-filled hub registration.
class Api::V1::Accounts::RottaHubController < Api::V1::Accounts::BaseController
  # A street name or abbreviation plus a number, or a CEP: anything less
  # (a city, a neighbourhood) is not a confirmed address for the contract.
  STREET = /\b(rua|r\.|av\.?|avenida|travessa|tv\.?|alameda|al\.|estrada|est\.|rodovia|rod\.|pra[cç]a|largo|servid[aã]o|via|quadra|qd\.?|condom[ií]nio)(\s|$)/i
  # Brasília and other planned areas have no street name: "SQNW 305, Bloco A",
  # "QI 15 Conjunto 3", "SHIS QL 10". These count as an address when a number follows.
  PLANNED_AREA = /\b((?-i:S[A-Z]{1,4}|Q[A-Z]{1,2}|CL[NS]|EQ[NS]{1,2})|bloco|bl\.|conjunto|conj\.|lote|apto\.?|apartamento)\s*\d/i
  CEP = /\b\d{5}-?\d{3}\b/

  # The inventory pop-up sends whole driver documents: no second copy of the
  # body under rotta_hub (logs are filtered in filter_parameter_logging.rb).
  wrap_parameters false

  before_action :ensure_configured, except: [:divergence_check, :divergence_override, :closing_gaps, :quote_cubage, :recalculate_cubage, :quote_history, :contact_photo, :driver_photo, :link_preview, :link_preview_image, :route, :route_insights, :antt_status, :archived_cleanup, :ai_credits]
  before_action :set_contact, only: [:quote_cubage, :recalculate_cubage, :quote_history, :contact_photo, :refresh, :remind, :reminder, :resend_document, :cancel_document, :outside_papers, :outside_signature, :download_document, :driver_documents, :inventory_drafts, :freight_driver, :unlink_freight_driver, :payments, :update_payment, :payment_text, :payment_scan, :documents]
  before_action :set_freight, only: [:driver_documents, :inventory_drafts, :freight_driver, :unlink_freight_driver, :payments, :update_payment, :payment_text]

  # Never 502, 503 or 504 with a message: the Easypanel proxy swaps the body for
  # its own "Not Found" page, and the agent never reads why. 424 goes through.
  rescue_from RottaHub::Client::Error do |error|
    render json: { error: error.message }, status: :failed_dependency
  end

  rescue_from RottaHub::PaymentDesk::Error, RottaHub::OutsideSignature::Error do |error|
    render json: { error: error.message }, status: :unprocessable_entity
  end

  rescue_from RottaHub::DocumentDesk::Error, RottaHub::ContractDraft::Error do |error|
    render json: { error: error.message }, status: :unprocessable_entity
  end

  def refresh
    RottaHub::Sync.new(Current.account).sync_contact!(@contact)
    render json: { contact: @contact.reload.push_event_data }
  end

  def remind
    envelope_id = params.require(:envelope_id).to_s
    docs = Array(RottaHub::TrailStore.value_for(@contact)&.dig('freights')).flat_map { |freight| freight['docs'].to_h.values }
    unless docs.any? { |doc| doc['envelope_id'] == envelope_id && doc['can_remind'] }
      return render json: { error: 'Este documento não está aguardando assinatura.' }, status: :unprocessable_entity
    end

    # Two people on the same notice: the client gets one message, not two.
    key = "#{reminder_key(envelope_id)}:sending"
    return render json: { error: 'Alguém da equipe acabou de enviar este lembrete.' }, status: :conflict unless Redis::Alfred.set(key, 1, nx: true, ex: 2.minutes.to_i)

    begin
      RottaHub::Client.new.remind(envelope_id: envelope_id, agent: Current.user.name)
    rescue RottaHub::Client::Error
      Redis::Alfred.delete(key)
      raise
    end
    sent = { at: Time.current.iso8601, agent: Current.user.name }
    Redis::Alfred.set(reminder_key(envelope_id), sent.to_json, ex: 60.days.to_i)
    render json: { ok: true, reminder: sent }
  end

  # The last reminder of a document, so two people do not charge the same
  # signature within minutes.
  def reminder
    envelope_id = params.require(:envelope_id).to_s
    return head :not_found unless trail_docs.any? { |doc| doc['envelope_id'] == envelope_id }

    value = Redis::Alfred.get(reminder_key(envelope_id))
    render json: { reminder: value && JSON.parse(value) }
  end

  # "Reenviar": check tells who receives it (or why it cannot go) and sends
  # nothing; the real one takes some seconds and answers through payment_job.
  def resend_document
    resend = RottaHub::DocumentResend.new(Current.account, @contact, params.require(:envelope_id).to_s, agent: Current.user.name)
    return render json: resend.check if ActiveModel::Type::Boolean.new.cast(params[:check])

    start_payment_job('A ClickSign não respondeu agora. Espere um minuto e confira antes de tentar de novo.') { resend.call }
  end

  # Cancels a document still waiting for signatures (the same check as the
  # reminder: only one shown on this contact's trail), then reads the trail
  # again so every copy of it in the chat shows "cancelado" at once.
  def cancel_document
    envelope_id = params.require(:envelope_id).to_s
    unless trail_docs.any? { |doc| doc['envelope_id'] == envelope_id && doc['can_remind'] }
      return render json: { error: 'Este documento não está aguardando assinatura.' }, status: :unprocessable_entity
    end

    RottaHub::Client.new.cancel(envelope_id: envelope_id, agent: Current.user.name)
    RottaHub::Sync.new(Current.account).sync_contact!(@contact)
    render json: { ok: true, contact: @contact.reload.push_event_data }
  end

  # "Assinou por fora": the PDFs the client sent since the contract went out.
  def outside_papers
    render json: { papers: RottaHub::OutsideSignature.new(@contact, params.require(:envelope_id)).papers }
  end

  # A contract signed by GOV.BR or on paper is signed everywhere in the chat
  # from this click on; undo takes the mark back.
  def outside_signature
    signature = RottaHub::OutsideSignature.new(@contact, params.require(:envelope_id), user: Current.user)
    params[:op].to_s == 'undo' ? signature.undo! : signature.mark!(way: params[:way], message_id: params[:message_id])
    RottaHub::Sync.new(Current.account).sync_contact!(@contact)
    render json: { ok: true, contact: @contact.reload.push_event_data }
  end

  # The PDF of a trail document: kind "original" (as sent) or "signed".
  def download_document
    envelope_id = params.require(:envelope_id).to_s
    kind = params[:kind].to_s
    return render json: { error: 'Download inválido.' }, status: :unprocessable_entity unless %w[original signed].include?(kind)
    document = trail_docs.find { |doc| doc['envelope_id'] == envelope_id }
    return render json: { error: 'Documento não encontrado na trilha deste cliente.' }, status: :not_found unless document

    outside = kind == 'signed' && document['outside'].present?
    bytes, file_name = outside ? RottaHub::OutsideSignature.new(@contact, envelope_id).paper : RottaHub::Client.new.download(envelope_id: envelope_id, kind: kind)
    response.headers['Cache-Control'] = 'private, no-store'
    send_data bytes, type: 'application/pdf', disposition: 'attachment', filename: file_name
  end

  def drafts
    conversation = Current.account.conversations.find_by!(display_id: params.require(:conversation_id))
    authorize conversation, :show?

    draft = RottaHub::Client.new.create_draft(draft_payload(conversation))
    render json: { url: "#{RottaHub::Client.base_url}/?draft=#{draft['id']}" }
  end

  # The three documents, made and sent from the chat (RottaHub::DocumentDesk).
  # Drawing, reading and sending take some seconds: they run beside the request
  # and the window asks payment_job for the result.
  def documents
    operation = params.require(:op).to_s
    conversation = params[:conversation_id].present? ? Current.account.conversations.find_by!(display_id: params[:conversation_id]) : nil
    authorize conversation, :show? if conversation
    return render json: { error: 'Esta conversa é de outro cliente.' }, status: :unprocessable_entity if conversation && conversation.contact_id != @contact.id

    desk = RottaHub::DocumentDesk.new(@contact, user: Current.user, conversation: conversation)
    options = document_params
    return render json: desk.run(operation, options) if RottaHub::DocumentDesk::QUICK.include?(operation)

    start_payment_job('Não foi possível concluir agora. Tente de novo.') { desk.run(operation, options) }
  end

  # "Fazer contrato" on an incoming message with the client's document.
  def contract_drafts
    conversation = Current.account.conversations.find_by!(display_id: params.require(:conversation_id))
    authorize conversation, :show?
    message = conversation.messages.incoming.find(params.require(:message_id))

    url = RottaHub::ContractDraft.new(conversation: conversation, message: message, user: Current.user).call
    render json: { url: url, labels: close_client(conversation) }
  rescue RottaHub::ContractDraft::Error => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # "Fazer contrato" pop-up: the AI reads the whole conversation with deep
  # reasoning and audits what it found (up to a few minutes), beside the
  # request; the pop-up asks for the result (contract_check) until it is there.
  def contract_preview
    conversation = Current.account.conversations.find_by!(display_id: params.require(:conversation_id))
    authorize conversation, :show?
    # Without a document (the client is being registered by hand) there is no message.
    message = params[:message_id].present? ? conversation.messages.incoming.find(params[:message_id]) : nil
    user = Current.user
    job_id = SecureRandom.uuid
    key = contract_check_key(job_id)
    # Read ahead when the document arrived: the result is ready at once.
    ready = RottaHub::ContractPrecheck.ready(conversation)
    if ready
      Redis::Alfred.set(key, { status: 'done', result: ready['result'], prechecked_at: ready['at'] }.to_json, ex: 15.minutes.to_i)
      return render json: { job_id: job_id }, status: :accepted
    end

    # Newer messages: what was already checked shows at once, and the reading
    # goes on behind it.
    before = RottaHub::ContractPrecheck.latest(conversation)
    Redis::Alfred.set(key, { status: 'reading', result: before&.dig('result'), prechecked_at: before&.dig('at') }.compact.to_json, ex: 15.minutes.to_i)
    Thread.new do
      Rails.application.executor.wrap do
        result = waited_precheck(conversation)
        unless result
          signature = RottaHub::ContractPrecheck.signature(conversation)
          result = RottaHub::ContractDraft.new(conversation: conversation, message: message, user: user).preview
          RottaHub::ContractPrecheck.store_result(conversation, signature, result)
        end
        Redis::Alfred.set(key, { status: 'done', result: result }.to_json, ex: 15.minutes.to_i)
      rescue StandardError => e
        Rails.logger.warn("[rotta_hub] contract preview #{e.class}")
        Redis::Alfred.set(key, { status: 'failed', error: 'Não foi possível conferir a conversa agora.' }.to_json, ex: 15.minutes.to_i)
      end
    end
    render json: { job_id: job_id }, status: :accepted
  end

  def contract_check
    value = Redis::Alfred.get(contract_check_key(params.require(:job_id).to_s))
    return render json: { status: 'failed', error: 'Conferência expirada. Abra de novo.' }, status: :not_found unless value

    render json: JSON.parse(value)
  end

  # Inventory pop-up: reads one driver document (CNH, vehicle document or ANTT)
  # as soon as it is dropped. The hub keeps the file for the draft. Reading
  # takes longer than a web request may last, so it runs beside the request and
  # the pop-up asks for the result (driver_document) until it is there.
  def driver_documents
    file = params.require(:file).permit(:name, :content_type, :data).to_h
    pages = Array(params[:pages]).first(2).map { |page| page.permit(:mimeType, :data).to_h }
    payload = { session: params.require(:session).to_s, slot: params[:slot].to_s.presence || 'auto', file: file, pages: pages,
                text: params[:text].to_s.first(20_000) }
    job_id = SecureRandom.uuid
    key = driver_document_key(job_id)
    Redis::Alfred.set(key, { status: 'reading' }.to_json, ex: 10.minutes.to_i)
    Thread.new do
      Rails.application.executor.wrap do
        result = RottaHub::Client.new(timeout: RottaHub::Client::DOCUMENT_READ_TIMEOUT_SECONDS).read_driver_document(payload)
        Redis::Alfred.set(key, { status: 'done', result: result }.to_json, ex: 10.minutes.to_i)
      rescue StandardError => e
        message = e.is_a?(RottaHub::Client::Error) ? e.message : 'Não foi possível ler o documento.'
        Redis::Alfred.set(key, { status: 'failed', error: message }.to_json, ex: 10.minutes.to_i)
      end
    end
    render json: { job_id: job_id }, status: :accepted
  end

  def driver_document
    value = Redis::Alfred.get(driver_document_key(params.require(:job_id).to_s))
    return render json: { status: 'failed', error: 'Leitura expirada. Envie o documento de novo.' }, status: :not_found unless value

    render json: JSON.parse(value)
  end

  # Financeiro of the client's profile: parcels, partial amounts, the history
  # and what was paid to the driver and the crew.
  def payments
    render json: RottaHub::PaymentDesk.new(@contact, @freight['id'], user: Current.user).finance
  end

  # The closed clients side by side: who paid, who has a parcel to receive.
  def payments_overview
    scope = Current.account.conversations.tagged_with(RottaPickup::CLOSED_LABEL)
    scope = Conversations::PermissionFilterService.new(scope, Current.user, Current.account).perform
    rows = scope.includes(:rotta_pickup, contact: { avatar_attachment: :blob }).order(last_activity_at: :desc).limit(300).to_a.uniq(&:contact_id).map do |conversation|
      contact = conversation.contact
      pickup = conversation.rotta_pickup || RottaPickup.from_name(conversation)
      { conversation_id: conversation.display_id, pickup: pickup&.conversation_dates,
        contact: contact.push_event_data.slice(:id, :name, :thumbnail)
                        .merge(custom_attributes: contact.custom_attributes.to_h.slice(RottaHub::TrailStore::KEY, RottaHub::Payments::KEY)) }
    end
    render json: { items: rows + canceled_rows(rows) }
  end

  def update_payment
    finance = RottaHub::PaymentDesk.new(@contact, @freight['id'], user: Current.user)
                                   .run(params.permit(:op, :stage, :paid, :paid_at, :amount, :reason, :cost, :total, :from, amounts: %i[sinal coleta entrega]))
    render json: finance.merge(contact: @contact.reload.push_event_data)
  end

  # The message is written beside the request and goes to the message field of
  # the agent, never straight to the client.
  def payment_text
    conversation = payment_conversation
    options = { kind: params[:kind].to_s, stage: params[:stage].presence, tone: params[:tone].to_s, instruction: params[:instruction].to_s }
    contact = @contact
    freight_id = @freight['id']
    start_payment_job('Não foi possível escrever a mensagem agora.') do
      RottaHub::PaymentTexts.new(contact, freight_id, conversation: conversation).call(**options)
    end
  end

  # Another wording for the welcome of the driver's group; nothing is saved
  # or sent here.
  def group_welcome
    options = { text: params[:text].to_s, creator: params[:creator].to_s, places: Array(params[:places]).first(2), avoid: params[:avoid].to_s }
    start_payment_job('Não foi possível reescrever a mensagem agora.') { RottaHub::GroupWelcome.new.call(**options) }
  end

  # "Conferir pagamentos agora": reads the conversation at once. With dry_run
  # it only says what it would mark.
  def payment_scan
    conversation = payment_conversation
    return render json: { error: 'Conversa não encontrada.' }, status: :not_found if conversation.nil?

    dry_run = params[:dry_run] == true
    start_payment_job('Não foi possível conferir a conversa agora.') do
      RottaHub::PaymentWatch.new(conversation).call(dry_run: dry_run, files: 8)
    end
  end

  def payment_job
    value = Redis::Alfred.get(payment_job_key(params.require(:job_id).to_s))
    return render json: { status: 'failed', error: 'O pedido expirou. Tente de novo.' }, status: :not_found unless value

    render json: JSON.parse(value)
  end

  # Inventory pop-up: the driver and documents the agent confirmed go to the hub,
  # which opens the freight's inventory tab already filled.
  def inventory_drafts
    driver = params.require(:driver).permit(:driverName, :driverDocument, :driverCNH, :driverCategory, :driverValidity,
                                            :driverBirthDate, :driverRNTRC, :vehiclePlate, :vehicleModel, :driverPhone).to_h
    files = Array(params[:files]).first(3).map { |entry| entry.permit(:path, :name, :content_type, :size, :type).to_h }
    draft = RottaHub::Client.new.create_inventory_draft(
      phone: @contact.phone_number.to_s.gsub(/\D/, ''), freight_id: @freight['id'], driver: driver,
      driver_id: params[:driver_id].to_s.presence, files: files, session: params.require(:session).to_s
    )
    RottaHub::DocumentDesk.grant!(@contact, 'draft', draft['id'])
    render json: { url: "#{RottaHub::Client.base_url}/?draft=#{draft['id']}&tab=inventario", draft_id: draft['id'] }
  end

  # Inventory pop-up: the driver already linked to this freight in the hub.
  def freight_driver
    render json: RottaHub::Client.new.freight_driver(@freight['id'])
  end

  # Inventory pop-up "Desvincular": the driver leaves this freight only.
  def unlink_freight_driver
    render json: RottaHub::Client.new.unlink_freight_driver(@freight['id'])
  end

  # Inventory pop-up: asks WhatsApp (through the Uazapi instance) whether the
  # driver's number has an account. Old accounts are often registered without
  # the extra 9, so the digit count alone says nothing. Nothing is sent.
  def driver_whatsapp
    digits = national_phone
    return render json: { status: 'invalid' } unless digits

    render json: RottaHub::WhatsappCheck.new.call(digits)
  end

  # The driver's WhatsApp photo for the freight card (204 when hidden).
  def driver_photo
    digits = national_phone
    photo = RottaHub::DriverPhoto.new.call(digits) if digits
    return head :no_content unless photo

    response.headers['Cache-Control'] = 'private, max-age=3600'
    send_data photo[:body], type: photo[:type], disposition: 'inline'
  end

  # WhatsApp-style preview of a link in a message (title, site, picture).
  def link_preview
    preview = RottaHub::LinkPreview.new.call(params.require(:url))
    return head :no_content unless preview

    response.headers['Cache-Control'] = 'private, max-age=3600'
    render json: preview.except(:image).merge(has_image: preview[:image].present?)
  end

  # Route map (sidebar "Mapa" and the map window): the same Google Routes call
  # the calculator uses, by car, without toll data. Cached for a few hours.
  def route
    origin = params.require(:origin).to_s.strip.first(300)
    destination = params.require(:destination).to_s.strip.first(300)
    raise ArgumentError, 'Origem e destino são obrigatórios' if origin.blank? || destination.blank?

    cache_key = "rotta_hub:route:v1:#{Digest::SHA256.hexdigest("#{origin.downcase}|#{destination.downcase}")}"
    data = Rails.cache.fetch(cache_key, expires_in: 6.hours) do
      ::RottaCalculator::GoogleRoutesClient.new.call(origin: origin, destination: destination)
    end
    response.headers['Cache-Control'] = 'private, max-age=3600'
    render json: data
  rescue ActionController::ParameterMissing, ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_entity
  rescue ::RottaCalculator::ConfigurationError
    render json: { error: 'A rota ainda não está configurada neste ambiente.' }, status: :failed_dependency
  rescue ::RottaCalculator::UpstreamError => e
    Rails.logger.warn("[RottaHub] route: #{e.message}")
    render json: { error: 'Não foi possível traçar essa rota agora. Confira os endereços.' }, status: :failed_dependency
  end

  # Smart warnings for the route (ferry, dirt road, no-parking street, truck
  # restrictions). Loaded after the map, so the route itself never waits.
  def route_insights
    origin = params.require(:origin).to_s.strip.first(300)
    destination = params.require(:destination).to_s.strip.first(300)
    raise ArgumentError, 'Origem e destino são obrigatórios' if origin.blank? || destination.blank?

    cache_key = "rotta_hub:route_insights:v6:#{Digest::SHA256.hexdigest("#{origin.downcase}|#{destination.downcase}")}"
    data = Rails.cache.read(cache_key)
    if data
      response.headers['Cache-Control'] = 'private, max-age=600'
      return render json: data
    end

    # The map data can take longer than a web request may last, so it runs in
    # the background and the page asks again until it is ready.
    start_route_insights(cache_key, origin, destination)
    response.headers['Cache-Control'] = 'no-store'
    render json: { pending: true }, status: :accepted
  rescue ActionController::ParameterMissing, ArgumentError => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # Antes de enviar: conflitos entre o rascunho e o que ja foi dito na conversa.
  # A assistente de IA (n8n) manda o telefone do cliente e revise=true: recebe
  # tambem o texto corrigido quando ha conflito.
  def divergence_check
    conversation = if params[:conversation_id].present?
                     Current.account.conversations.find_by!(display_id: params[:conversation_id])
                   else
                     conversation_for_phone(params.require(:phone))
                   end
    return render(json: { divergences: [], checked: false, reason: 'no_conversation' }) if conversation.nil?

    authorize conversation, :show?
    response.headers['Cache-Control'] = 'no-store'
    revise = ActiveModel::Type::Boolean.new.cast(params[:revise])
    mode = params[:mode].to_s == 'card' ? :card : :message
    render json: RottaHub::DivergenceCheck.new(conversation, params.require(:draft).to_s, revise: revise, mode: mode,
                                                                                          customer_text: params[:customer_text]).call
  end

  # Isabela (n8n): pendencias do fechamento deste cliente (moveis sem nome,
  # caixas sem quantidade), pelo WhatsApp dele.
  def closing_gaps
    conversation = conversation_for_phone(params.require(:phone))
    return render(json: { gaps: [], text: '' }) if conversation.nil?

    authorize conversation, :show?
    response.headers['Cache-Control'] = 'no-store'
    gaps = RottaHub::ClosingGaps.new(conversation).call
    situation = RottaHub::ClientSituation.new(conversation).text
    # Another person already asked for the quote of this move. '' when it fails.
    linked = Rotta::LinkedQuotes::Context.new(conversation).text
    # The assistant reads `text` before every answer.
    render json: gaps.merge('situation' => situation, 'linked' => linked, 'text' => [situation, linked, gaps['text']].compact_blank.join("\n\n"))
  end

  # O atendente viu o alerta da trava e enviou mesmo assim: fica uma linha na conversa.
  def divergence_override
    conversation = Current.account.conversations.find_by!(display_id: params.require(:conversation_id))
    authorize conversation, :show?
    list = params[:divergences].is_a?(Array) ? params[:divergences] : []
    items = list.first(3).filter_map do |item|
      next unless item.respond_to?(:permit)

      item.permit(:topic, :draft, :said, :said_by, :said_at, :why).to_h.transform_values { |v| v.to_s.first(300) }
    end
    note = RottaHub::DivergenceCheck.note!(conversation, :override, items, actor: Current.user&.name)
    render json: { ok: note.present? }
  end

  # Cubagem e veiculo do ultimo orcamento da calculadora (perfil da mudanca).
  def quote_cubage
    data = RottaHub::QuoteCubage.new(@contact).call
    return render(json: { error: 'Cubagem indisponível agora.' }, status: :failed_dependency) if data.nil?

    response.headers['Cache-Control'] = 'private, no-store'
    render json: data.merge('check' => RottaHub::CubageCheck.saved_for(@contact))
  end

  # "Recalcular" beside the cubage: the AI measures the list on screen again,
  # item by item. It only looks at the volume, never at the price.
  def recalculate_cubage
    contact = @contact
    items = params.require(:items).to_s.first(12_000)
    start_payment_job('Não foi possível recalcular a cubagem agora. Tente de novo.') do
      check = RottaHub::CubageCheck.new(contact, items, quote: RottaHub::QuoteCubage.new(contact).call)
      check.save!(check.call)
    end
  end

  # Every quote sent to the contact, for the timeline of the move profile.
  def quote_history
    data = RottaHub::QuoteHistory.new(@contact).call
    return render(json: { error: 'Orçamentos indisponíveis agora.' }, status: :failed_dependency) if data.nil?

    response.headers['Cache-Control'] = 'private, no-store'
    render json: data
  end

  # Situacao do RNTRC do motorista (lido na ANTT do pop-up do inventario), pela
  # lista aberta e gratuita da ANTT guardada no banco do chat.
  def antt_status
    data = RottaHub::RntrcRegistry.new.lookup(params.require(:rntrc).to_s.first(30))
    response.headers['Cache-Control'] = data['status'] == 'found' ? 'private, max-age=600' : 'no-store'
    render json: data
  rescue ActionController::ParameterMissing => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  # What is left on OpenRouter (Rotta::OpenRouterCredits). refresh=true is the
  # "Atualizar" button.
  def ai_credits
    response.headers['Cache-Control'] = 'no-store'
    credits = Rotta::OpenRouterCredits.new.call(force: ActiveModel::Type::Boolean.new.cast(params[:refresh]))
    render json: Rotta::OpenRouterCredits.for_user(credits, Current.user)
  rescue Rotta::OpenRouterCredits::Error => e
    render json: { error: e.message }, status: :failed_dependency
  end

  # Relatorio da limpeza diaria dos arquivados (so administradores): quem
  # seria apagado no modo de teste e o registro do que ja foi apagado (ids).
  def archived_cleanup
    return head :forbidden unless Current.account_user&.administrator?

    job = RottaArchivedConversationRetentionJob
    render json: { report: job.report, log: job.log.last(200) }
  end

  def start_route_insights(cache_key, origin, destination)
    return unless Rails.cache.write("#{cache_key}:running", true, expires_in: 2.minutes, unless_exist: true)

    Thread.new do
      Rails.application.executor.wrap do
        data = RottaHub::RouteInsights.new(origin: origin, destination: destination).call
        Rails.cache.write(cache_key, data, expires_in: data['osm'] == 'ok' ? 24.hours : 10.minutes)
      rescue StandardError => e
        Rails.logger.warn("[RottaHub] route_insights: #{e.class} #{e.message.first(80)}")
        Rails.cache.write(cache_key, { 'warnings' => [], 'error' => e.class.name }, expires_in: 2.minutes)
      ensure
        Rails.cache.delete("#{cache_key}:running")
      end
    end
  end
  private :start_route_insights

  def link_preview_image
    picture = RottaHub::LinkPreview.new.image(params.require(:url))
    return head :no_content unless picture

    response.headers['Cache-Control'] = 'private, max-age=86400'
    send_data picture[:body], type: picture[:type], disposition: 'inline'
  end

  # The contact's WhatsApp photo in full size, for the photo viewer. Kept for
  # six hours so reopening the photo does not ask WhatsApp again.
  def contact_photo
    photo = Rails.cache.fetch("rotta_hub:contact_photo:#{@contact.id}", expires_in: 6.hours, skip_nil: true) do
      RottaHub::ContactPhoto.new.call(@contact.phone_number)
    end
    return head :no_content unless photo

    response.headers['Cache-Control'] = 'private, max-age=3600'
    send_data photo[:body], type: photo[:type], disposition: 'inline'
  end

  private

  # Who gave up is no longer in Clientes Fechados, and may still have money to
  # get back.
  def canceled_rows(rows)
    known = rows.map { |row| row[:contact][:id] }
    contacts = Current.account.contacts.where("custom_attributes->'rotta_hub'->'freights' @> ?::jsonb", [{ status: RottaHub::Cancellation::STATUS }].to_json)
                      .where.not(id: known).includes(avatar_attachment: :blob).limit(100)
    scope = Conversations::PermissionFilterService.new(Current.account.conversations.where(contact_id: contacts.map(&:id)), Current.user, Current.account).perform
    talks = scope.order(last_activity_at: :desc).to_a.uniq(&:contact_id).index_by(&:contact_id)
    contacts.filter_map do |contact|
      next unless talks[contact.id]

      { conversation_id: talks[contact.id].display_id, pickup: nil,
        contact: contact.push_event_data.slice(:id, :name, :thumbnail)
                        .merge(custom_attributes: contact.custom_attributes.to_h.slice(RottaHub::TrailStore::KEY, RottaHub::Payments::KEY)) }
    end
  end

  # Everything RottaHub::DocumentDesk reads: what is not named here arrives empty
  # (spec/services/rotta_hub/document_desk_params_spec.rb compares the two).
  def document_params
    params.permit(:freight_id, :draft_id, :message_id, :file_id, :document_type, :envelope_id, :seal, :deadline_days, :signing_order,
                  :since, :new_id, :accept_signed, :reason, :detail, :money, :received, :archive, :day, types: [], excluded_files: [], accepted: [], copy_emails: [], emails: [], file: [:name, :content_type, :data], values: {}).to_h
  end

  # A Brazilian number without the country code, or nil.
  def national_phone
    digits = params.require(:phone).to_s.gsub(/\D/, '').sub(/\A55(?=\d{10,11}\z)/, '')
    digits if digits.match?(/\A[1-9][1-9](?:9\d{8}|\d{8})\z/)
  end

  # A background check for this conversation is already running: wait for it
  # instead of reading the conversation twice.
  def waited_precheck(conversation)
    return unless RottaHub::ContractPrecheck.running?(conversation)

    deadline = RottaHub::ContractPrecheck::READING_LIMIT.from_now
    while Time.current < deadline
      sleep 2
      ready = RottaHub::ContractPrecheck.ready(conversation)
      return ready['result'] if ready
      return unless RottaHub::ContractPrecheck.running?(conversation)
    end
    nil
  end

  def contract_check_key(job_id)
    "rotta_hub:contract_check:#{Current.account.id}:#{Current.user.id}:#{job_id}"
  end

  # Scoped to the agent who sent the file: nobody else can read its result.
  def driver_document_key(job_id)
    "rotta_hub:driver_document:#{Current.account.id}:#{Current.user.id}:#{job_id}"
  end

  def reminder_key(envelope_id)
    "rotta_hub:reminder:#{Current.account.id}:#{envelope_id}"
  end

  def payment_job_key(job_id)
    "rotta_hub:payment_job:#{Current.account.id}:#{Current.user.id}:#{job_id}"
  end

  def start_payment_job(failure)
    job_id = SecureRandom.uuid
    key = payment_job_key(job_id)
    Redis::Alfred.set(key, { status: 'working' }.to_json, ex: 10.minutes.to_i)
    Thread.new do
      Rails.application.executor.wrap do
        Redis::Alfred.set(key, { status: 'done', result: yield }.to_json, ex: 10.minutes.to_i)
      rescue StandardError => e
        Rails.logger.warn("[rotta_hub] payment job #{e.class} #{e.message.to_s.first(120)}")
        message = [RottaHub::PaymentTexts::Error, RottaHub::GroupWelcome::Error, RottaHub::CubageCheck::Error, RottaHub::Client::Error,
                   RottaHub::DocumentDesk::Error, RottaHub::ContractDraft::Error].any? { |type| e.is_a?(type) } ? e.message : failure
        details = e.is_a?(RottaHub::Client::Error) ? e.details.slice('code', 'review') : {}
        Redis::Alfred.set(key, { status: 'failed', error: message }.merge(details).to_json, ex: 10.minutes.to_i)
      end
    end
    render json: { job_id: job_id }, status: :accepted
  end

  # The open conversation, when it is this contact's; otherwise the latest one.
  def payment_conversation
    scope = Current.account.conversations.where(contact_id: @contact.id)
    conversation = (params[:conversation_id].present? && scope.find_by(display_id: params[:conversation_id])) || scope.order(last_activity_at: :desc).first
    authorize conversation, :show? if conversation
    conversation
  end

  def trail_docs
    Array(RottaHub::TrailStore.value_for(@contact)&.dig('freights')).flat_map { |freight| freight['docs'].to_h.values }
  end

  # Only a freight the hub already shows on this contact's trail.
  def set_freight
    freight_id = params.require(:freight_id).to_s
    @freight = Array(RottaHub::TrailStore.value_for(@contact)&.dig('freights')).find { |freight| freight['id'] == freight_id }
    render json: { error: 'Frete não encontrado na trilha deste cliente.' }, status: :not_found unless @freight
  end

  # Ultima conversa do contato com esse WhatsApp (com ou sem o 9 e o 55).
  def conversation_for_phone(phone)
    digits = phone.to_s.split('@').first.to_s.gsub(/\D/, '')
    digits = digits[2..] if digits.length >= 12 && digits.start_with?('55')
    return if digits.length < 10

    ddd = digits[0, 2]
    contacts = Current.account.contacts.where("regexp_replace(coalesce(phone_number, ''), '\\D', '', 'g') LIKE ?", "%#{digits[-8..]}")
    ids = contacts.select(:id, :phone_number).select do |contact|
      local = contact.phone_number.to_s.gsub(/\D/, '')
      local = local[2..] if local.length >= 12 && local.start_with?('55')
      local.start_with?(ddd)
    end.map(&:id)
    return if ids.empty?

    Current.account.conversations.where(contact_id: ids).order(last_activity_at: :desc).first
  end

  def ensure_configured
    return if RottaHub::Client.configured?

    render json: { error: 'Integração com o hub não configurada.' }, status: :failed_dependency
  end

  def set_contact
    @contact = Current.account.contacts.find(params[:contact_id])
    authorize @contact, :show?
  end

  # Only the phone, the confirmed addresses and the pickup date go to the hub:
  # the name and documents come from the hub's AI document reader.
  # Opening the contract moves the client to Clientes Fechados. A problem with
  # the label never holds the contract: it is tried again when it is sent.
  def close_client(conversation)
    labels = RottaHub::ClosedLabel.for_draft(conversation.reload, key: "#{conversation.id}:#{SecureRandom.uuid}")
    status = labels.apply!
    { status: status, contact_name: RottaHub::ClosedLabel.plain_name(conversation.contact), reason: 'draft' }.merge(labels.changes)
  rescue StandardError => e
    Rails.logger.warn("[rotta_hub] closed label on the draft: #{e.class}")
    nil
  end

  def draft_payload(conversation)
    profile = conversation.contact.custom_attributes.to_h['rotta_move_profile'].to_h
    {
      phone: conversation.contact.phone_number.to_s.gsub(/\D/, ''),
      origin_address: confirmed_address(profile['origin_address']) || confirmed_address(profile['origin']),
      destination_address: confirmed_address(profile['destination_address']) || confirmed_address(profile['destination']),
      collection_date: conversation.rotta_pickup&.starts_on&.iso8601,
      conversation_id: conversation.display_id
    }
  end

  def confirmed_address(value)
    text = value.to_s.squish
    text if text.match?(CEP) || (text.match?(STREET) && text.match?(/\d/)) || text.match?(PLANNED_AREA)
  end
end
