# The "Mesma mudança" card of one contact: everybody linked to it, with what the
# team needs to know who is who. Only the team sees it.
class Rotta::LinkedQuotes::Card
  LL = Rotta::LinkedQuotes

  # `visible`: whether the person looking may open a conversation.
  # `remote`: false leaves the calculator alone (the notice in the conversation).
  def initialize(contact, remote: true, &visible)
    @contact = contact
    @remote = remote
    @visible = visible || ->(_conversation) { true }
  end

  def links
    items = LL::Store.links(@contact)
    others = Contact.where(account_id: @contact.account_id, id: items.pluck('contact_id')).index_by(&:id)
    items.filter_map { |item| describe(others[item['contact_id']], item) if others[item['contact_id']] }
         .sort_by { |item| item['state'] == LL::CONFIRMED ? 0 : 1 }
  end

  # One line of the search to link by hand.
  def found(contact)
    moves = LL::Moves.new(contact, remote: false)
    move = moves.open.first || moves.all.first
    person(contact, moves).merge('route' => move&.route, 'date' => move&.date_text, 'stage' => moves.stage)
  end

  private

  # Of the two, the move is the one of who asked for the quote.
  def describe(other, item)
    theirs = LL::Moves.new(other, remote: @remote && item['role'] == LL::QUOTED)
    moves = item['role'] == LL::QUOTED ? theirs : LL::Moves.new(@contact, remote: @remote)
    move = moves.find(item['move'])
    person(other, theirs).merge(
      item.slice('role', 'state', 'relation', 'source', 'why', 'at', 'by'),
      'stage' => theirs.stage, 'move' => move && details(move)
    )
  end

  def person(contact, moves)
    talk = moves.conversations.find { |conversation| @visible.call(conversation) }
    { 'contact_id' => contact.id, 'name' => LL.display_name(contact), 'thumbnail' => contact.avatar_url.presence,
      'conversation_id' => talk&.display_id }
  end

  def details(move)
    move.quote(nil).except('stage').merge(
      'route' => move.route, 'finished' => move.finished, 'contract' => move.contract,
      'freight' => move.freight.to_h['code'], 'lacking' => LL::Notice.lacking(move)
    )
  end
end
