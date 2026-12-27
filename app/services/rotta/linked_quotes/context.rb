# What the assistant must know about a linked move before every answer. Only the
# database is read. Where it goes: next to RottaHub::ClientSituation, in
# Api::V1::Accounts::RottaHubController#closing_gaps.
class Rotta::LinkedQuotes::Context
  LL = Rotta::LinkedQuotes
  MAX_ITEMS = 60
  MAX_LIST = 1500
  NEVER = 'Nunca diga a esta pessoa o endereço completo, o CPF ou documento da outra.'.freeze

  def initialize(conversation)
    @contact = conversation.contact
  end

  # '' when there is no link, or when it is about a move that is over.
  def text
    @contact.reload
    links = LL::Store.links(@contact)
    link = links.find { |item| item['state'] == LL::CONFIRMED } || links.first
    other = link && Contact.find_by(account_id: @contact.account_id, id: link['contact_id'])
    return '' if other.nil?
    return waiting if [@contact, other].any? { |contact| LL::Store.private?(contact) }
    return waiting if link['state'] != LL::CONFIRMED || LL::Refusal.after_link?(@contact, other, link)

    link['role'] == LL::QUOTED ? came(other, link) : quoted(other, link)
  rescue StandardError => e
    Rails.logger.warn("[rotta] vinculo: contexto indisponivel contact=#{@contact&.id} #{e.class}")
    ''
  end

  private

  def waiting
    'MESMA MUDANÇA, EM DÚVIDA: a equipe está conferindo se esta pessoa e outra tratam da mesma mudança. Não conte nada e não confirme nada sobre ' \
      'orçamento, cidade, data ou itens de outra pessoa. Se ela perguntar, diga que a equipe já vai confirmar.'
  end

  def came(other, link)
    moves = LL::Moves.new(other, remote: false)
    move = moves.find(link['move'])
    return '' if move.nil? || move.finished

    <<~TEXT.squish
      MESMA MUDANÇA (conferido): esta pessoa veio tratar da mudança que #{LL.first_name(other)}#{" (#{relation(link)})" if relation(link)} já cotou
      em outro WhatsApp. #{facts(moves, move)}. #{service(move)} O que já foi informado não precisa ser pedido de novo.
      #{missing(move)} É um frete e um contrato só. #{NEVER}
      Se ela mudar data, endereço, itens ou preço, não confirme sozinha: diga que vai conferir com a equipe.
    TEXT
  end

  def quoted(other, link)
    moves = LL::Moves.new(@contact, remote: false)
    move = moves.find(link['move'])
    return '' if move.nil? || move.finished

    "MESMA MUDANÇA (conferido): #{LL.first_name(other)} também fala desta mudança, em outro WhatsApp. É um frete e um contrato só. " \
      "Se este cliente disser que não conhece ou não autorizou, não discuta: diga que a equipe vai conferir. #{NEVER}"
  end

  def relation(link)
    LL.kinship(link['relation'])&.sub(/\A[oa] /, '')
  end

  def facts(moves, move)
    [move.route, move.date_text.present? ? "coleta #{move.date_text}" : nil,
     move.price && "último orçamento #{RottaHub::FreightTotal.brl(move.price)}#{' (vencido, precisa confirmar o valor)' if move.expired?}",
     moves.stage && "etapa #{moves.stage}"].compact_blank.join(', ')
  end

  # What the quote was made for, as the profile keeps it.
  def service(move)
    profile = move.profile.to_h
    items = profile['items'].to_s.lines.map { |line| line.sub(/\A[^\p{L}\d\[]+/, '').squish }.compact_blank
    shown = items.first(MAX_ITEMS).join('; ').truncate(MAX_LIST)
    helpers = { 'na origem' => 'helpers_origin', 'no destino' => 'helpers_destination' }.filter_map do |where, field|
      "#{profile[field].to_i} #{where}" if profile[field].present?
    end
    [("Lista do orçamento: #{shown}#{" (e mais #{items.size - MAX_ITEMS})" if items.size > MAX_ITEMS}." if items.any?),
     ("Ajudantes: #{helpers.join(', ')}." if helpers.any?)].compact.join(' ')
  end

  def missing(move)
    list = LL::Notice.lacking(move)
    list.any? ? "Ainda falta: #{list.join(', ')}." : ''
  end
end
