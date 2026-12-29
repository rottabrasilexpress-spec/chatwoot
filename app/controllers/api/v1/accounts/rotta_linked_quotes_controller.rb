# Two people, one move (Rotta::LinkedQuotes).
#
# POST rotta/linked_quotes is the assistant's, with the same credential as
# rotta_hub/closing_gaps. The status is decided on the server; the assistant only
# asks what is missing, and `person` and `quote` exist only when it is proven:
#   need_phone | not_found | needs_detail | several | confirmed | already_linked | ask_team
#
# POST rotta/linked_quotes/private is hers too: who is speaking asked for secrecy,
# or told of a situation of risk. The answer is always the same.
#
# The others are the team's, on the card "Mesma mudança".
class Api::V1::Accounts::RottaLinkedQuotesController < Api::V1::Accounts::BaseController
  LL = Rotta::LinkedQuotes
  SAID = [:from_phone, :conversation_id, :phone, :name, :relation, :customer_text, :source_message_id, { details: [:origin, :destination, :date] }].freeze
  RELATION = /[^\p{L} -]/

  before_action :no_store
  before_action :set_contact, only: [:index, :search, :link, :undo, :allow]
  before_action :set_other, only: [:link, :undo]

  def index
    render json: { links: card(remote: params[:brief].blank?).links }
  end

  def create
    said = params.permit(*SAID)
    speaker = conversation_of(said)
    authorize speaker, :show? if speaker
    render json: LL::Request.new(speaker, said.to_h).call.as_json
  end

  # What the client wrote is not kept, only that a person has to look.
  def reserve
    said = params.permit(:from_phone, :conversation_id, :customer_text, :source_message_id)
    speaker = conversation_of(said) unless said[:from_phone].to_s.end_with?('@g.us')
    return render(json: { error: 'Conversa não encontrada.' }, status: :not_found) if speaker.nil?

    authorize speaker, :show?
    source = said[:source_message_id].to_s.first(200)
    others = LL::Store.private!(speaker.contact, source: source)
    LL::Notice.new(speaker, source_id: source).reserved(others) if others.any?
    render json: { status: 'ok' }
  end

  # "Tirar a marca": only the team.
  def allow
    LL::Store.private_off!(@contact, by: Current.user&.name)
    index
  end

  def search
    found = LL::People.new(Current.account).search(params[:q].to_s.first(80)).reject { |contact| contact.id == @contact.id }
    render json: { people: found.map { |contact| card.found(contact) } }
  end

  # "Confirmar vínculo", or by hand. `quoted_id`: who asked for the quote; without
  # it, a doubt keeps who was who and a new link takes the other person.
  def link
    return render(json: { error: 'Tire antes a marca de sigilo deste cliente.' }, status: :unprocessable_entity) if LL::Store.private?(@contact)
    return render(json: { error: "Abra antes a conversa de #{LL.first_name(@other)}." }, status: :unprocessable_entity) if LL::Store.private?(@other)

    old = LL::Store.link(@contact, @other.id)
    mine = params[:quoted_id].present? ? params[:quoted_id].to_i == @contact.id : old&.dig('role') == LL::CAME
    came, quoted = mine ? [@other, @contact] : [@contact, @other]
    LL::Store.link!(came: came, quoted: quoted, state: LL::CONFIRMED, force: true, by: Current.user&.name, source: old ? nil : 'equipe',
                    call: (LL::Handoff.waiting(params[:phone]) if params[:phone].present?),
                    relation: params[:relation].to_s.gsub(RELATION, '').squish.first(30).presence)
    talk = LL::Moves.new(quoted, remote: false).conversation
    handoff = LL::Handoff.new(talk) if talk && (params[:phone].present? || old)
    params[:phone].present? ? handoff&.call_soon(came) : handoff&.call_again(came)
    Rotta::LinkedCarryJob.perform_later(quoted.id, came.id)
    index
  end

  def undo
    link = LL::Store.link(@contact, @other.id)
    LL::Store.undo!(@contact, @other, by: Current.user&.name)
    quoted, came = link.to_h['role'] == LL::CAME ? [@contact, @other] : [@other, @contact]
    Rotta::LinkedCarryJob.perform_later(quoted.id, came.id, link) if link
    index
  end

  private

  def no_store
    response.headers['Cache-Control'] = 'no-store'
  end

  def set_contact
    @contact = Current.account.contacts.find(params.require(:contact_id))
    authorize @contact, :show?
  end

  def set_other
    @other = params[:phone].present? ? new_person : Current.account.contacts.find(params.require(:other_contact_id))
    return if performed?

    authorize @other, :show?
    render json: { error: 'Escolha outra pessoa.' }, status: :unprocessable_entity if @other.id == @contact.id
  end

  # A number typed by the team that is not in the chat yet.
  def new_person
    talk = LL::Moves.new(@contact, remote: false).conversation
    person = LL::Handoff.new(talk).by_hand(params[:phone].to_s, params[:name].to_s.gsub(RELATION, '').squish.first(60)) if talk
    render json: { error: 'Este número não tem WhatsApp. Confira e tente de novo.' }, status: :unprocessable_entity if person.nil?
    person
  end

  def conversation_of(said)
    return Current.account.conversations.find_by!(display_id: said[:conversation_id]) if said[:conversation_id].present?

    LL::People.new(Current.account).conversation_of(said[:from_phone])
  end

  def card(remote: true)
    @contact.reload
    LL::Card.new(@contact, remote: remote) { |conversation| policy(conversation).show? }
  end
end
