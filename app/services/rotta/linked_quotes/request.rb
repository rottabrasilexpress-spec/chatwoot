require 'digest'

# The assistant says that somebody else asked for the quote. Everything is
# decided here: the answer is a status with an instruction for her, and what
# belongs to the move only goes along once it is proven (see the contract of the
# endpoint in Api::V1::Accounts::RottaLinkedQuotesController).
class Rotta::LinkedQuotes::Request
  LL = Rotta::LinkedQuotes
  Store = LL::Store
  Refusal = LL::Refusal
  Proof = LL::Proof
  # Guesses of the route or the day, in 24 hours, before a person takes over.
  MAX_WRONG = 3
  # Wrong details about one person's move, ever.
  MAX_WRONG_EVER = 6
  MAX_CUSTOMER_TEXT = 8000
  # Different numbers before it looks like somebody asking who is a client.
  MAX_PHONES = 3

  GUIDANCE = {
    'need_phone' => 'Falta o WhatsApp com DDD de quem pediu o orçamento. Peça numa frase só, junto com o nome se ainda não souber. ' \
                    'Não diga que achou nada.',
    'own_phone' => 'Esse é o número da própria pessoa que está falando. Peça o WhatsApp com DDD de quem pediu o orçamento.',
    'not_found' => 'Nada com esse número. Confira o número com a pessoa uma vez só. Se continuar sem achar, siga a coleta normal, sem culpar ninguém.',
    'not_found_again' => 'Não achei de novo. Não peça o número outra vez: siga a coleta normal. A equipe já foi avisada para procurar.',
    'needs_name' => 'Falta o nome de quem pediu o orçamento. Pergunte só isso. Não diga preço, itens, cidade, data nem que achou.',
    'needs_detail' => 'Falta confirmar que é a mesma mudança. Pergunte de qual cidade para qual cidade vai, ou o dia da coleta, sem dar nenhuma ' \
                      'pista. Não diga preço, itens, cidade, data nem endereço, e não diga se o que a pessoa falou está certo ou errado.',
    'several' => 'Falta saber de qual mudança a pessoa está falando. Pergunte de qual cidade para qual cidade, ou o dia da coleta, sem listar opções ' \
                 'e sem dizer preço, itens, cidade, data nem endereço.',
    'confirmed' => 'É a mesma mudança. Fale do orçamento em poucas palavras, pergunte se é esse mesmo e siga o fechamento normal. O que já foi ' \
                   'informado não precisa ser pedido de novo. Nunca diga endereço completo, CPF ou documento da outra pessoa.',
    'already_linked' => 'As duas pessoas já estão ligadas na mesma mudança. Siga de onde parou, sem perguntar de novo quem pediu o orçamento. Nunca ' \
                        'diga endereço completo, CPF ou documento da outra pessoa.',
    'ask_team' => 'Não conte nada e não confirme nada. Diga que vai conferir com a equipe e que já retornam, e siga ajudando no que não depende disso.'
  }.freeze

  # What to ask, in one word, for who reads the answer by program. It depends only
  # on what the person already said, never on what is right (see #detail_to_ask).
  ASK = { 'needs_name' => 'name', 'not_found' => 'number', 'not_found_again' => 'nothing' }.freeze

  Answer = Struct.new(:status, :guidance, :ask, :again, :person, :quote, keyword_init: true) do
    def as_json(*)
      to_h.compact.transform_keys(&:to_s)
    end
  end

  # `speaker`: the conversation of whoever is writing now, nil when none exists.
  def initialize(speaker, params)
    @conversation = speaker
    @contact = speaker&.contact
    @said = params.to_h.stringify_keys
    details = @said['details']
    @details = details.respond_to?(:to_h) && !details.is_a?(Array) && !details.is_a?(String) ? details.to_h.stringify_keys : {}
  end

  def call
    return ask_team('sigilo') if said('from_phone').end_with?('@g.us')
    return answer('not_found') if @contact.nil?
    return deny if quoted_someone? && texts.any? { |text| Refusal.denies?(text, names: linked_names) }
    return ask_team('sigilo') if strange?([said('name'), *linked_names]) || Refusal.strange?(relation)

    by_number
  end

  private

  def said(field)
    value = @said[field]
    value.is_a?(String) || value.is_a?(Numeric) ? value.to_s.first(1200).strip : ''
  end

  def relation
    said('relation').first(40)
  end

  def strange?(names)
    Refusal.strange?(texts.join("\n"), names: names)
  end

  def wrong_ever(quoted)
    Store.wrong_total(@contact.reload, quoted.id)
  end

  def linked_names
    @linked_names ||= @conversation.account.contacts.where(id: Store.links(@contact).pluck('contact_id')).map { |contact| LL.display_name(contact) }
  end

  # What the client wrote now, and in the last hours: the request to keep it
  # from somebody usually comes in another message. What a person of the team
  # already saw when linking the two does not count again.
  def texts
    @texts ||= begin
      seen = Store.links(@contact).filter_map { |item| Time.zone.parse(item['at']) if item['by'] && item['state'] == LL::CONFIRMED }.max
      recent = Refusal.texts(@contact, since: [Refusal::RECENT.ago, seen].compact.max, limit: Refusal::RECENT_TEXTS)
      # The end is what matters: the assistant adds there the line "segredo: ...".
      [*@said['customer_text'].to_s.last(MAX_CUSTOMER_TEXT).lines, *recent.reverse].compact_blank
    end
  end

  # ---------- who

  def by_number
    key = Proof.phone_key(said('phone'))
    return linked_before || answer('need_phone') if key.nil?
    return answer('need_phone', guidance: 'own_phone') if key == Proof.phone_key(@contact.phone_number)

    saved = people.by_phone(key).reject { |contact| contact.id == @contact.id }
    # Saved twice, maybe with another name: the mark of one is enough.
    @reserved = saved.any? { |contact| Store.private?(contact) }
    found = narrowed(saved)
    return answer('need_phone') if found.many? && !found.all? { |contact| same_person?(contact, found.first) }

    linked_before(found) || check(found, key)
  end

  # A landline and a mobile may share the last eight digits: the exact number
  # wins, along with the same person saved twice.
  def narrowed(found)
    exact = found.find { |contact| Proof.same_phone?(said('phone'), contact.phone_number) }
    exact ? found.select { |contact| same_person?(contact, exact) } : found
  end

  def same_person?(one, other)
    one.id == other.id || Proof.name?(LL.display_name(one), [LL.display_name(other)])
  end

  def people
    @people ||= LL::People.new(@conversation.account)
  end

  # Already together, by either side. Another number is another story, and the
  # team decides it.
  def linked_before(found = nil)
    ids = found&.map(&:id)
    links = Store.links(@contact).select { |item| item['state'] == LL::CONFIRMED }
    return if links.empty?

    link = ids ? links.find { |item| ids.include?(item['contact_id']) } : links.first
    other = link && @conversation.account.contacts.find_by(id: link['contact_id'])
    return (ask_team('outra_pessoa') if ids) if other.nil?
    return ask_team('sigilo_de_quem_cotou', other) if @reserved || [@contact, other].any? { |contact| Store.private?(contact) }
    return ask_team('negou', other) if Refusal.after_link?(@contact, other, link)

    move = LL::Moves.new(link['role'] == LL::QUOTED ? other : @contact)
    current = move.find(link['move'])
    return ask_team('finalizada', other) if current.nil? || current.finished

    answer('already_linked', person: other, quote: current.quote(move.stage))
  end

  def check(found, key)
    return not_found(key) if found.empty?

    quoted, moves = best_of(found)
    tries = try(key)
    return ask_team('muitos_numeros') if phones(tries) > MAX_PHONES
    return ask_team('sigilo') if Store.private?(@contact) || strange?(moves.names)
    return ask_team('sigilo_de_quem_cotou', quoted) if @reserved
    return ask_team('desfeito', quoted) if Store.undone?(@contact, quoted.id)
    return ask_team('negou', quoted) if Refusal.after_link?(@contact, quoted, Store.link(@contact, quoted.id))
    return ask_team('sigilo_de_quem_cotou', quoted) if Refusal.kept_secret?(quoted, names: [LL.display_name(@contact)])
    return ask_team('muitos_chutes', quoted) if tries.count { |item| item['wrong'] } >= MAX_WRONG || wrong_ever(quoted) >= MAX_WRONG_EVER

    decide(quoted, moves, key)
  end

  # One number saved twice (with and without the ninth digit): whoever has the move.
  def best_of(found)
    list = found.map { |contact| [contact, LL::Moves.new(contact)] }
    list.max_by { |contact, moves| [moves.open.size, moves.all.size, contact.last_activity_at.to_i] }
  end

  # ---------- whether it is the same move

  def decide(quoted, moves, key)
    named = Proof.name?(said('name'), moves.names)
    return ask_team('sem_orcamento', quoted) if moves.all.empty?

    matched = matching(moves.open)
    proven = named && matched.one? && !day_against?(matched)
    return ask_team('finalizada', quoted) if moves.open.empty?
    return ask_team('contrato', quoted, matched.first, doubt: proven) if moves.open.all?(&:contract?) || (proven && matched.first.contract?)
    return answer('needs_detail', guidance: 'needs_name') if Proof.name_words(said('name')).empty?
    return ask_team('nome', quoted, matched.first, doubt: matched.one?) unless named

    return confirm(quoted, moves, matched.first) if proven
    return wrong_day(quoted, matched, key) if day_against?(matched)
    return answer('several') if matched.many? || (moves.open.many? && !detail?)
    return ask_team('finalizada', quoted) if matching(moves.all).any?

    wrong_guess(quoted, moves, key)
  end

  def detail?
    origin || destination || days.any?
  end

  def origin
    @origin ||= Proof.place(detail('origin'))
  end

  def destination
    @destination ||= Proof.place(detail('destination'))
  end

  def days
    @days ||= Proof.days(detail('date'))
  end

  def detail(field)
    value = @details[field]
    value.is_a?(String) ? value.first(Proof::MAX_TEXT) : ''
  end

  # Both cities right, or the day right with no city against it. The day alone
  # may be wrong: people change it. With two moves it must point to only one.
  def matching(moves)
    by_route = moves.select { |move| compare(move) == :route }
    by_day = moves.select { |move| day?(move) }
    return by_day.reject { |move| compare(move) == :other } if by_route.empty?

    both = by_route & by_day
    return both if both.one?

    by_route | by_day
  end

  def day?(move)
    Proof.same_day?(days, move.days, move.ranges) == true
  end

  # A right route with a wrong day proves nothing.
  def day_against?(moves)
    moves.any? && moves.all? { |move| Proof.same_day?(days, move.days, move.ranges) == false }
  end

  # :route when both cities match, :other when one of them is different.
  def compare(move)
    results = [origin, destination].zip(move.places).map { |said, known| Proof.compare_places(said, known) }
    return :other if results.include?(:other)

    :route if results.none?(&:nil?) && results.count(:typo) <= 1
  end

  # Asked again once, without saying what is wrong; then a person looks.
  def wrong_day(quoted, matched, key)
    tries = try(key, wrong: 'data', about: quoted.id)
    return ask_team('data_errada', quoted, matched.first, doubt: matched.one?) if tries.count { |item| item['wrong'] == 'data' } > 1

    answer('needs_detail')
  end

  def wrong_guess(quoted, moves, key)
    against = detail? && moves.open.all? { |move| compare(move) == :other || Proof.same_day?(days, move.days, move.ranges) == false }
    tries = try(key, wrong: true, about: quoted.id) if against
    return ask_team('muitos_chutes', quoted) if tries && tries.count { |item| item['wrong'] } > MAX_WRONG

    answer('needs_detail')
  end

  def confirm(quoted, moves, move)
    result = Store.link!(came: @contact, quoted: quoted, state: LL::CONFIRMED, relation: relation.presence, source: 'isabela',
                         move: saved(move), proof: compare(move) == :route ? 'rota' : 'data')
    # Undone, or refused by whoever asked for the quote, while this was running.
    return ask_team('desfeito', quoted) if result == :kept && !linked?(quoted)

    Rotta::LinkedCarryJob.perform_later(quoted.id, @contact.id)
    notice.confirmed(quoted, moves, move)
    answer(result == :kept ? 'already_linked' : 'confirmed', person: quoted, quote: move.quote(moves.stage))
  end

  def linked?(quoted)
    Store.link(@contact.reload, quoted.id)&.dig('state') == LL::CONFIRMED
  end

  def saved(move)
    { 'key' => move.key, 'freight_id' => move.freight.to_h['id'] }.compact
  end

  # ---------- not found, not told

  # Never answers by the name alone: it would tell who is a client. The team sees
  # the person with that name and that route, to link by hand.
  def not_found(key)
    tries = try(key, missing: true)
    return ask_team('muitos_numeros') if phones(tries) > MAX_PHONES
    return answer('not_found') if tries.count { |item| item['missing'] } < 2

    quoted, moves, move = by_name
    doubt(quoted, 'numero', move) if quoted
    notice.not_found(quoted, moves, move)
    answer('not_found', guidance: 'not_found_again')
  end

  def by_name
    found = people.by_name(said('name')).reject { |contact| contact.id == @contact.id || Store.private?(contact) }.first(5).filter_map do |contact|
      moves = LL::Moves.new(contact, remote: false)
      match = matching(moves.open)
      [contact, moves, match.first] if match.one?
    end
    found.first if found.one?
  end

  # The same guess again is one guess; the same number, in another message, is
  # the second time it was not found.
  def try(key, **result)
    said = [key, said('name'), detail('origin'), detail('destination'), detail('date')]
    said << (said('source_message_id').presence || last_message_id) if result[:missing]
    phone = Digest::SHA256.hexdigest("#{@contact.id}:#{key}").first(12)
    Store.try!(@contact, key: Digest::SHA256.hexdigest(said.join("\0")).first(16), phone: phone, **result)
  end

  def last_message_id
    @conversation.messages.where(message_type: :incoming).maximum(:id)
  end

  def phones(tries)
    tries.pluck('phone').uniq.size
  end

  def quoted_someone?
    Store.links(@contact).any? { |item| item['role'] == LL::CAME }
  end

  # Whoever asked for the quote is writing, and says the other is a stranger.
  def deny
    others = Store.links(@contact).select { |item| item['role'] == LL::CAME }.pluck('contact_id')
    others = @conversation.account.contacts.where(id: others).to_a
    others.each { |other| Store.contest!(@contact, other, 'negou') }
    notice.denied(others.first)
    answer('ask_team')
  end

  # ---------- answers

  def ask_team(why, quoted = nil, move = nil, doubt: false)
    doubt(quoted, why, move) if doubt
    notice.ask_team(why, quoted)
    answer('ask_team')
  end

  def doubt(quoted, why, move)
    Store.link!(came: @contact, quoted: quoted, state: LL::DOUBT, relation: relation.presence, source: 'isabela', why: why,
                move: (saved(move) if move))
  end

  def notice
    @notice ||= LL::Notice.new(@conversation, relation: relation, name: said('name').first(60), source_id: said('source_message_id'))
  end

  def detail_to_ask
    origin && destination && days.empty? ? 'date' : 'route'
  end

  def answer(status, guidance: status, person: nil, quote: nil)
    Answer.new(status: status, guidance: GUIDANCE.fetch(guidance), ask: %w[needs_detail several].include?(guidance) ? detail_to_ask : ASK[guidance],
               again: (true if guidance == 'not_found_again'),
               person: person && { 'first_name' => LL.first_name(person) }, quote: quote)
  end
end
