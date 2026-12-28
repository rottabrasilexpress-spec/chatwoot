# "Mudança futura" (24/12/2026): a client whose move is still months away.
#
# The follow-up of the quote has fixed delays and archived the client about two
# weeks later, even when the move was only in March. Clients with this label
# wait in their own queue, in n8n, by the date they gave: one message about 45
# days before the move and another about 20 days before. Without a date the
# assistant asks once after 30 days. The label is the authority: whoever loses
# it leaves the queue.
class RottaFollowUp::Future
  LABEL = 'mudanca-futura'.freeze
  ENDPOINT = 'https://saas.via-cargo.com/webhook/rotta-chatwoot-future-admin-v1'.freeze
  STAGES = %w[
    contato-instantaneo primeiro-contato segundo-contato terceiro-contato ultimo-contato
    orcamento-instantaneo orcamento-feito orcamento-tentativa-2 orcamento-tentativa-3 orcamento-tentativa-4
    orcamento-5-dias orcamento-10-dias orcamento-15-dias
  ].freeze
  CLOSED = %w[emitir-contrato clientes-fechados finalizados arquivado arquivados].freeze
  MONTHS = %w[Janeiro Fevereiro Março Abril Maio Junho Julho Agosto Setembro Outubro Novembro Dezembro].freeze
  PRECISIONS = %w[day month none].freeze

  # The message goes to the person on the screen.
  class Refused < StandardError; end

  def self.key(label)
    label.to_s.parameterize.sub(/\A\d+-/, '')
  end

  # The labels a conversation keeps after a change (Conversation#settle_rotta_future_label).
  # The label comes in alone among the follow-up stages and leaves as soon as
  # the client moves on: a new quote, Kelvin, a contract.
  def self.settle(previous, current)
    current = Array(current)
    keys = current.map { |label| key(label) }
    return current unless keys.include?(LABEL)

    added = keys - Array(previous).map { |label| key(label) }
    moved_on = keys.intersect?(CLOSED) || (added.exclude?(LABEL) && added.intersect?(STAGES + ['kelvin']))
    return current.reject { |label| key(label) == LABEL } if moved_on
    return current.reject { |label| STAGES.include?(key(label)) } if added.include?(LABEL)

    current
  end

  def initialize(account, user)
    @account = account
    @user = user
  end

  def list(conversation = nil)
    titles = label_titles
    return [] if titles.empty?

    scope = @account.conversations.tagged_with(titles, any: true)
    scope = scope.where(id: conversation.id) if conversation
    labelled = scope.includes(:contact, taggings: :tag).distinct.to_a
    return [] if labelled.empty?

    rows = remote('list', conversation_ids: labelled.map(&:display_id)).index_by { |row| row['conversation_id'].to_i }
    labelled.map { |item| present(item, rows[item.display_id]) }.sort_by { |row| [row['next_at'].to_s.presence || '9', row['conversation_id']] }
  end

  # The date typed by the team is the one that counts: it also goes to
  # "Perfil da mudança", so the two never disagree. `typed: false`: the client
  # said it and the AI read it, so the profile keeps its own reading.
  def set(conversation, date:, precision:, said: nil, typed: true)
    precision = PRECISIONS.include?(precision.to_s) ? precision.to_s : 'none'
    day = precision == 'none' ? nil : parse_day(date)
    raise Refused, 'Essa conversa já está fechada ou arquivada.' if keys_of(conversation).intersect?(CLOSED)

    title = label_titles.first
    raise Refused, 'A etiqueta Mudança futura não existe mais nesta conta.' unless title

    profile = profile_of(conversation.contact)
    text = said.presence || spoken(day, precision)
    row = remote('set', conversation_id: conversation.display_id, phone: conversation.contact&.phone_number,
                        customer_name: conversation.contact&.name, date: day&.iso8601, precision: precision, said: text,
                        origin: profile['origin'], destination: profile['destination']).first
    raise Refused, 'Uma mensagem está saindo agora para esse cliente. Tente de novo em um minuto.' unless row

    type_in_profile(conversation.contact, text) if day && typed
    conversation.update_labels(conversation.label_list.to_a + [title]) unless keys_of(conversation).include?(LABEL)
    present(conversation.reload, row)
  end

  def dispatch_now(conversation)
    raise Refused, 'Esse cliente não está mais na Mudança futura.' unless keys_of(conversation).include?(LABEL)

    row = remote('dispatch_now', conversation_id: conversation.display_id).first
    raise Refused, 'Marque a data antes de enviar.' unless row

    present(conversation, row)
  end

  # Only the queue and its label: the client keeps every other label.
  def cancel(conversation)
    kept = conversation.label_list.to_a.reject { |label| self.class.key(label) == LABEL }
    remote('cancel', conversation_id: conversation.display_id)
    conversation.update_labels(kept) if kept.length != conversation.label_list.length
  end

  private

  def remote(action, payload)
    response = RottaFollowUp::AdminClient.post(ENDPOINT, payload.merge(action: action, by: @user&.name || 'automático'))
    body = response.body.is_a?(Hash) ? response.body : {}
    raise Refused, body['error'] if response.status == 422 && body['error'].present?
    raise RottaFollowUp::AdminClient::RequestError, 'A fila da Mudança futura não respondeu. Tente de novo.' unless response.status.between?(200, 299)

    Array(body['rows'])
  end

  def present(conversation, row)
    contact = conversation.contact
    (row || { 'status' => 'waiting' }).merge(
      'account_id' => conversation.account_id,
      'conversation_id' => conversation.display_id,
      'customer_name' => contact&.name.presence || row.to_h['customer_name'],
      'phone' => contact&.phone_number,
      'thumbnail' => contact&.avatar_url.to_s,
      'profile_date' => profile_of(contact)['move_date'].to_s
    )
  end

  def profile_of(contact)
    Rotta::TypedProfile.hash_at(contact&.custom_attributes.to_h, Rotta::TypedProfile::PROFILE_KEY)
  end

  def type_in_profile(contact, text)
    typed = { Rotta::TypedProfile::PROFILE_KEY => { 'move_date' => text }, Rotta::TypedProfile::INPUT_KEY => ['move_date'] }
    contact.with_lock { contact.update!(custom_attributes: Rotta::TypedProfile.merge(contact.custom_attributes, typed)) }
  end

  def spoken(day, precision)
    return '' unless day

    precision == 'day' ? day.strftime('%d/%m/%Y') : "#{MONTHS[day.month - 1]}/#{day.year}"
  end

  def parse_day(value)
    Date.iso8601(value.to_s)
  rescue ArgumentError
    raise Refused, 'Escolha a data da mudança.'
  end

  def keys_of(conversation)
    conversation.label_list.map { |label| self.class.key(label) }
  end

  def label_titles
    @label_titles ||= @account.labels.pluck(:title).select { |title| self.class.key(title) == LABEL }
  end
end
