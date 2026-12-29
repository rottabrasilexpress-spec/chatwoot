# The mark of a link on the two contacts. Both are written together, under the
# lock of both rows (always in the same order), and only this key changes:
# other writers of the contact's attributes keep what is theirs.
class Rotta::LinkedQuotes::Store
  LL = Rotta::LinkedQuotes
  MAX_UNDONE = 10
  MAX_TRIES = 20
  TRIES_FOR = 24.hours

  class << self
    def value_for(contact)
      value = contact&.custom_attributes.to_h[LL::KEY]
      value.is_a?(Hash) ? value : {}
    end

    def links(contact)
      Array(value_for(contact)['links'])
    end

    def link(contact, other_id)
      links(contact).find { |item| item['contact_id'] == other_id }
    end

    # The person this one came after, once nobody doubts it.
    def quoted_by(contact)
      links(contact).find { |item| item['role'] == LL::QUOTED && item['state'] == LL::CONFIRMED }
    end

    # Who asked for the quote and has another person going on with the move.
    def handed_over?(contact)
      links(contact).any? { |item| item['role'] == LL::CAME && item['state'] == LL::CONFIRMED }
    end

    def undone?(contact, other_id)
      Array(value_for(contact)['undone']).any? { |item| item['contact_id'] == other_id }
    end

    # Asked for secrecy: nothing about this client is told until the team says so.
    # It has no end, and never keeps what was written.
    def private?(contact)
      value_for(contact)['private'].present?
    end

    # When the team last took the mark off: what was written before is settled.
    def private_off_at(contact)
      at = value_for(contact).dig('private_off', 'at')
      Time.zone.parse(at) if at
    end

    # The links that were working wait for the team. Returns the other people of
    # them, empty when there is nothing new to say. The mark goes first: a link
    # made at the same time sees it under the lock.
    def private!(contact, source: nil)
      marked = change(contact) do |value|
        next false if value['private'].present? || (source.present? && value.dig('private_off', 'source') == source)

        value['private'] = { 'at' => now, 'source' => source.presence }.compact
      end
      contact.reload
      return [] unless private?(contact)

      ids = links(contact).select { |item| item['state'] == LL::CONFIRMED }.pluck('contact_id')
      others = Contact.where(account_id: contact.account_id, id: ids).to_a.select { |other| contest!(contact, other, LL::RESERVED) }
      broadcast(contact) if marked
      others
    end

    def private_off!(contact, by:)
      changed = change(contact) do |value|
        old = value.delete('private')
        next false if old.blank?

        value['private_off'] = { 'at' => now, 'by' => by, 'source' => old['source'] }.compact
      end
      broadcast(contact) if changed
    end

    # `came` is talking about the move `quoted` asked the price of. Returns
    # :created, :confirmed (it was a doubt) or :kept. A doubt never weakens a
    # confirmed link, only a person (`force`) brings back what one undid, and
    # nobody links who asked for secrecy.
    def link!(came:, quoted:, state:, force: false, **details)
      result = :kept
      changed = write(came, quoted) do |mine, theirs|
        next false if mine['private'].present? || theirs['private'].present?

        old = mine['links'].find { |item| item['contact_id'] == quoted.id }
        next false if old && old['state'] == LL::CONFIRMED
        next false if !force && (mine['undone'].any? { |item| item['contact_id'] == quoted.id } || old&.dig('why') == 'negou')
        next false if old && state == LL::DOUBT && old['why'] == details[:why]

        result = old && state == LL::CONFIRMED ? :confirmed : :created
        entry = old.to_h.slice('relation', 'move', 'source').merge({ 'state' => state, 'at' => now }, details.stringify_keys.compact)
        put(mine, quoted.id, entry.merge('role' => LL::QUOTED))
        put(theirs, came.id, entry.merge('role' => LL::CAME))
      end
      changed ? result : :kept
    end

    # Something else about a link that is working, on the two sides.
    def annotate!(one, other, details)
      write(one, other) do |mine, theirs|
        sides = [[mine, other.id], [theirs, one.id]].filter_map { |value, id| value['links'].find { |item| item['contact_id'] == id } }
        next false if sides.size < 2

        sides.each { |item| item.merge!(details.deep_dup) }
      end
    end

    # The number the client passed to go on has no WhatsApp: the assistant asks
    # for it again. Only the last four digits are kept.
    def no_whatsapp!(contact, tail)
      change(contact) { |value| value['no_whatsapp'] = { 'number' => tail, 'at' => now } }
    end

    def no_whatsapp(contact)
      mark = value_for(contact)['no_whatsapp'].to_h
      mark['number'] if mark['at'].present? && Time.zone.parse(mark['at']) > 1.hour.ago
    end

    # Somebody said it is not so: the link waits for the team, and nothing of the
    # move is told until then.
    def contest!(one, other, why)
      write(one, other) do |mine, theirs|
        sides = [[mine, other.id], [theirs, one.id]].filter_map { |value, id| value['links'].find { |item| item['contact_id'] == id } }
        next false if sides.empty? || sides.all? { |item| item['why'] == why }

        sides.each { |item| item.merge!('state' => LL::DOUBT, 'why' => why, 'at' => now) }
      end
    end

    # "Desfazer": both marks go, and the assistant does not link them again.
    def undo!(one, other, by:)
      write(one, other) do |mine, theirs|
        found = [[mine, other.id], [theirs, one.id]].map do |value, id|
          old = value['links'].find { |item| item['contact_id'] == id }
          next unless old

          value['links'].delete(old)
          value['undone'] = (value['undone'].reject { |item| item['contact_id'] == id } +
                             [old.slice('relation', 'role').merge('contact_id' => id, 'at' => now, 'by' => by)]).last(MAX_UNDONE)
        end
        found.any?
      end
    end

    # A request of the assistant, kept for the limits. The same one again is not
    # counted twice. Returns the tries of the last day. `about`: whose move the
    # wrong detail was, for the limit that has no end.
    def try!(contact, key:, phone:, wrong: false, missing: false, about: nil)
      list = nil
      change(contact) do |value|
        list = value['tries'].select { |item| Time.zone.parse(item['at']) > TRIES_FOR.ago }
        old = list.find { |item| item['key'] == key }
        item = { 'key' => key, 'phone' => phone, 'at' => now, 'wrong' => wrong || old&.dig('wrong') || false, 'missing' => missing }
        next false if old && old.slice('wrong', 'missing') == item.slice('wrong', 'missing')

        value['wrong'][about.to_s] = value['wrong'][about.to_s].to_i + 1 if about && wrong && !old&.dig('wrong')
        list = (list - [old] + [item]).last(MAX_TRIES)
        value['tries'] = list
      end
      list
    end

    def wrong_total(contact, about)
      value_for(contact)['wrong'].to_h[about.to_s].to_i
    end

    # True for the first request that calls Caio about this, whoever arrives
    # together.
    def warn_once!(contact, about)
      change(contact) do |value|
        next false if value['warned'][about]

        value['warned'][about] = now
        true
      end
    end

    def broadcast(contact)
      contact.reload
      ActionCableBroadcastJob.perform_later(
        ["account_#{contact.account_id}"], Events::Types::CONTACT_UPDATED, contact.push_event_data.merge(account_id: contact.account_id)
      )
    end

    private

    def now
      Time.current.iso8601
    end

    def put(value, id, entry)
      value['links'] = value['links'].reject { |item| item['contact_id'] == id } + [entry.merge('contact_id' => id)]
      value['undone'] = value['undone'].reject { |item| item['contact_id'] == id }
      true
    end

    def write(one, other)
      raise ArgumentError, 'a contact cannot be linked to itself' if one.id == other.id

      changed = Contact.transaction do
        rows = Contact.where(account_id: one.account_id, id: [one.id, other.id]).order(:id).lock.index_by(&:id)
        values = [one, other].map { |contact| opened(rows.fetch(contact.id)) }
        next false unless yield(*values)

        [one, other].zip(values).each { |contact, value| save(contact, value) }
        true
      end
      [one, other].each { |contact| broadcast(contact) } if changed
      changed
    end

    # What only the server reads: the screens are not told.
    def change(contact)
      Contact.transaction do
        value = opened(Contact.lock.find(contact.id))
        next false unless yield(value)

        save(contact, value)
        true
      end
    end

    def opened(contact)
      value = value_for(contact).deep_dup
      %w[links undone tries].each { |list| value[list] = Array(value[list]) }
      %w[warned wrong].each { |field| value[field] = value[field].to_h }
      value
    end

    # As RottaHub::TrailStore: one key, no callbacks, so the n8n is not told of
    # a contact change that the client did not make.
    def save(contact, value)
      # rubocop:disable Rails/SkipsModelValidations
      Contact.where(id: contact.id).update_all(
        ["custom_attributes = jsonb_set(COALESCE(custom_attributes, '{}'::jsonb), '{#{LL::KEY}}', ?::jsonb, true)", value.compact_blank.to_json]
      )
      # rubocop:enable Rails/SkipsModelValidations
    end
  end
end
