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

  before_action :ensure_configured
  before_action :set_contact, only: [:refresh, :remind]

  rescue_from RottaHub::Client::Error do |error|
    render json: { error: error.message }, status: :bad_gateway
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

    RottaHub::Client.new.remind(envelope_id: envelope_id, agent: Current.user.name)
    render json: { ok: true }
  end

  def drafts
    conversation = Current.account.conversations.find_by!(display_id: params.require(:conversation_id))
    authorize conversation, :show?

    draft = RottaHub::Client.new.create_draft(draft_payload(conversation))
    render json: { url: "#{RottaHub::Client.base_url}/?draft=#{draft['id']}" }
  end

  # "Fazer contrato" on an incoming message with the client's document.
  def contract_drafts
    conversation = Current.account.conversations.find_by!(display_id: params.require(:conversation_id))
    authorize conversation, :show?
    message = conversation.messages.incoming.find(params.require(:message_id))

    url = RottaHub::ContractDraft.new(conversation: conversation, message: message, user: Current.user).call
    render json: { url: url }
  rescue RottaHub::ContractDraft::Error => e
    render json: { error: e.message }, status: :unprocessable_entity
  end

  private

  def ensure_configured
    return if RottaHub::Client.configured?

    render json: { error: 'Integração com o hub não configurada.' }, status: :service_unavailable
  end

  def set_contact
    @contact = Current.account.contacts.find(params[:contact_id])
    authorize @contact, :show?
  end

  # Only the phone, the confirmed addresses and the pickup date go to the hub:
  # the name and documents come from the hub's AI document reader.
  def draft_payload(conversation)
    profile = conversation.contact.custom_attributes.to_h['rotta_move_profile'].to_h
    {
      phone: conversation.contact.phone_number.to_s.gsub(/\D/, ''),
      origin_address: confirmed_address(profile['origin']),
      destination_address: confirmed_address(profile['destination']),
      collection_date: conversation.rotta_pickup&.starts_on&.iso8601,
      conversation_id: conversation.display_id
    }
  end

  def confirmed_address(value)
    text = value.to_s.squish
    text if text.match?(CEP) || (text.match?(STREET) && text.match?(/\d/)) || text.match?(PLANNED_AREA)
  end
end
