# The furniture the team takes apart at the pickup and puts together at the
# delivery, by name, and whether the person who does it was already hired.
class Rotta::Calendar::Fitters
  FIELDS = { 'origin' => 'disassembly_items', 'destination' => 'assembly_items' }.freeze
  # "Não", "NÃO (por conta do cliente)" and "Pendente" are no service. Read
  # without accents: /[ãa]/i does not match "Ã" in Ruby.
  NO_SERVICE = /\A(?:nao\b|nenhum|nada\b|sem\b|pendente\b|por conta d|-+\z)/
  LIMIT = 12

  def self.key(place)
    "#{place}_fitter"
  end

  def initialize(profile, plan)
    @profile = profile.is_a?(Hash) ? profile : {}
    @hired = plan&.helpers.to_h
  end

  # Another piece of furniture opens the question again.
  def place(place)
    items = items_of(FIELDS.fetch(place))
    return { items: [], status: 'none' } if items.empty?

    entry = @hired[self.class.key(place)].to_h
    return { items: items, status: 'pending' } if entry.empty? || (names(items) - names(entry['items'])).any?

    { items: items, status: 'hired', by: entry['by'], at: entry['at'] }
  end

  def to_h
    FIELDS.keys.index_with { |key| place(key) }
  end

  private

  # "• guarda-roupa; • sim → cama" as a list.
  def items_of(field)
    @profile[field].to_s.split(/\n|;\s*/).map { |line| line.sub(/\A(?:[•\-*✅❌]\uFE0F?\s*)+/, '').sub(/\Asim\s*(?:→|->|:|-)\s*/i, '').strip }
                   .reject { |line| line.blank? || plain(line).match?(NO_SERVICE) }.first(LIMIT)
  end

  def names(items)
    Array(items).map { |item| plain(item) }
  end

  def plain(text)
    I18n.transliterate(text.to_s).downcase.squish
  end
end
