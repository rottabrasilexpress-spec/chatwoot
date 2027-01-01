# Takes out of an answer, or of a live event, what this person may not see: the
# money of the company and the conversations of who leads it. It works at any depth,
# so a new screen that carries the same fields is covered too.
module Rotta::Team::Redaction
  PAYMENTS = %w[payments rotta_payments receipts].to_set.freeze
  DRIVER = %w[driver_value driver_value_helpers driver_cost driverCost driverValue costs costs_total costs_paid].to_set.freeze
  SECRET = %w[access_token].to_set.freeze
  # Kelvin and Caio talking with the number of the company.
  LEAD_PHONES = %w[5511965927865 5511991262866].freeze
  MONEY = /R\$[\s\u00a0]*\d[\d.,]*/
  GONE = Object.new.freeze

  module_function

  # Area code and the last eight digits: with or without the extra 9.
  def phone_key(value)
    digits = value.to_s.split('@').first.to_s.gsub(/\D/, '').sub(/\A55(?=\d{10,11}\z)/, '')
    digits.length < 10 ? nil : digits[0, 2] + digits[-8..]
  end

  def lead_phone?(value)
    key = phone_key(value)
    !key.nil? && LEAD_PHONES.any? { |phone| phone_key(phone) == key }
  end

  # private: the numbers of the conversations of the leads. A message carries only
  # that number, not who the conversation is with.
  def clean(data, can, private: Set.new)
    hidden = SECRET.dup
    hidden.merge(PAYMENTS) unless can['payments']
    hidden.merge(DRIVER) unless can['driver_value']
    walk(data, hidden, can, private)
  end

  def lead_conversations(account_id)
    numbers = LEAD_PHONES.flat_map { |phone| [phone, phone.sub(/\A(55\d\d)9/, '\1')] }
    contacts = Contact.where(account_id: account_id)
    ids = contacts.where(phone_number: numbers.map { |number| "+#{number}" }).or(contacts.where(identifier: numbers.map { |number| "#{number}@s.whatsapp.net" })).pluck(:id)
    ids.empty? ? Set.new : Conversation.where(account_id: account_id, contact_id: ids).pluck(:display_id).to_set
  end

  def walk(value, hidden, can, private)
    case value
    when Hash then hash(value, hidden, can, private)
    when Array then value.map { |item| walk(item, hidden, can, private) }.reject { |item| item.equal?(GONE) }
    when String then can['driver_value'] || !value.match?(/motorista/i) ? value : value.gsub(MONEY, 'valor oculto')
    else value
    end
  end

  def hash(value, hidden, can, private)
    return GONE if lead?(value) || private.include?(get(value, 'conversation_id').to_i)

    value = payment_note(value) if !can['payments'] && payment_note?(value)
    value.each_with_object({}) do |(key, item), kept|
      next if hidden.include?(key.to_s)

      item = walk(item, hidden, can, private)
      kept[key] = item unless item.equal?(GONE)
    end
  end

  def get(hash, key)
    hash[key].nil? ? hash[key.to_sym] : hash[key]
  end

  # A contact, or a conversation with that contact.
  def lead?(hash)
    return true if lead_phone?(get(hash, 'phone_number')) || lead_phone?(get(hash, 'identifier'))

    meta = get(hash, 'meta')
    sender = meta.is_a?(Hash) ? get(meta, 'sender') : nil
    contact = get(hash, 'contact')
    [sender, contact].any? { |who| who.is_a?(Hash) && lead?(who) }
  end

  # The cards "Sinal recebido · R$ ..." inside the conversation.
  def payment_note?(hash)
    attributes = get(hash, 'content_attributes')
    note = attributes.is_a?(Hash) ? get(attributes, 'rotta_hub') : nil
    note.is_a?(Hash) && get(note, 'doc') == 'payment'
  end

  def payment_note(hash)
    hash.to_h do |key, item|
      case key.to_s
      when 'content', 'processed_message_content' then [key, 'Pagamento atualizado']
      when 'content_attributes' then [key, item.reject { |name, _| name.to_s == 'rotta_hub' }]
      else [key, item]
      end
    end
  end

  def mentions?(value, keys)
    case value
    when Hash then value.any? { |key, item| (keys.include?(key.to_s) && item.present?) || mentions?(item, keys) }
    when Array then value.any? { |item| mentions?(item, keys) }
    else false
    end
  end
end
