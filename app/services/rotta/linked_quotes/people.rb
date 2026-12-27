# Finds people of the account by phone or by name, in every WhatsApp
# conversation, open, archived or finished.
class Rotta::LinkedQuotes::People
  LL = Rotta::LinkedQuotes
  NAME_SQL = Conversations::ContactSearchService::NAME_SQL
  LIMIT = 8

  def initialize(account)
    @account = account
  end

  # Area code + last eight digits, with or without +55 and the ninth digit.
  def by_phone(key)
    return [] if key.blank?

    digits = "regexp_replace(COALESCE(contacts.phone_number, ''), '\\D', '', 'g')"
    whatsapp.where("#{digits} LIKE ?", "%#{key[-8..]}").select { |contact| LL::Proof.phone_key(contact.phone_number) == key }
  end

  def by_name(name)
    words = LL::Proof.name_words(name).select { |word| word.length >= 3 }
    return [] if words.empty?

    # Whatever the first word brings is read again in Ruby, with the whole name.
    found = whatsapp.where("#{NAME_SQL} LIKE :part OR word_similarity(:word, #{NAME_SQL}) >= 0.6",
                           part: "%#{Contact.sanitize_sql_like(words.first)}%", word: words.first)
                    .reorder(last_activity_at: :desc).limit(60)
    found.select { |contact| LL::Proof.name?(name, [LL.display_name(contact)]) && words.all? { |word| holds?(contact, word) } }
  end

  # What a person of the team types to link by hand: a phone, or part of a name.
  def search(text)
    digits = text.to_s.gsub(/\D/, '')
    return by_phone(LL::Proof.phone_key(text)).first(LIMIT) if LL::Proof.phone_key(text)
    return [] if digits.length >= 6

    plain = LL.plain(text)
    return [] if plain.length < 2

    whatsapp.where("#{NAME_SQL} LIKE ?", "%#{Contact.sanitize_sql_like(plain)}%").reorder(last_activity_at: :desc).limit(LIMIT).to_a
  end

  # The conversation of the WhatsApp the assistant is answering.
  def conversation_of(phone)
    ids = by_phone(LL::Proof.phone_key(phone)).map(&:id)
    whatsapp_conversations.where(contact_id: ids).order(last_activity_at: :desc).first if ids.any?
  end

  private

  def whatsapp_conversations
    @account.conversations.joins(:inbox).where(inboxes: { channel_type: 'Channel::Api' })
  end

  def whatsapp
    @account.contacts.where(id: whatsapp_conversations.select(:contact_id))
  end

  def holds?(contact, word)
    LL::Proof.name_words(LL.display_name(contact)).any? { |known| LL::Proof.same_word?(word, known) }
  end
end
