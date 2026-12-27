# What proves that somebody knows the move: pure comparisons, no database.
# When in doubt nothing matches, and the person is only asked again.
module Rotta::LinkedQuotes::Proof
  ADDRESS = /\d|\A(?:rua|r|av|avenida|alameda|travessa|tv|rodovia|rod|estrada|praca|condominio|cond|edificio|ed|bloco|apto|apartamento|lote|quadra|cep)\b/
  STATES = {
    'ac' => 'acre', 'al' => 'alagoas', 'ap' => 'amapa', 'am' => 'amazonas', 'ba' => 'bahia', 'ce' => 'ceara', 'df' => 'distrito federal',
    'es' => 'espirito santo', 'go' => 'goias', 'ma' => 'maranhao', 'mt' => 'mato grosso', 'ms' => 'mato grosso do sul', 'mg' => 'minas gerais',
    'pa' => 'para', 'pb' => 'paraiba', 'pr' => 'parana', 'pe' => 'pernambuco', 'pi' => 'piaui', 'rj' => 'rio de janeiro',
    'rn' => 'rio grande do norte', 'rs' => 'rio grande do sul', 'ro' => 'rondonia', 'rr' => 'roraima', 'sc' => 'santa catarina',
    'sp' => 'sao paulo', 'se' => 'sergipe', 'to' => 'tocantins'
  }.freeze
  CITY_NAMES = {
    'bh' => 'belo horizonte', 'sampa' => 'sao paulo', 'rio' => 'rio de janeiro', 'floripa' => 'florianopolis',
    'poa' => 'porto alegre', 'rio preto' => 'sao jose do rio preto', 'sjc' => 'sao jose dos campos',
    'foz' => 'foz do iguacu', 'bc' => 'balneario camboriu', 'sao bernardo' => 'sao bernardo do campo',
    'sao caetano' => 'sao caetano do sul', 'campos' => 'campos dos goytacazes'
  }.freeze
  MONTHS = %w[janeiro fevereiro marco abril maio junho julho agosto setembro outubro novembro dezembro].freeze
  # Not a name: what comes before it, or the kinship said in its place.
  NAME_NOISE = %w[
    de da do dos das e o a meu minha dona seu sr sra senhor senhora dr dra doutor doutora nome
    esposa esposo marido mulher mae pai filho filha irmao irma amigo amiga tio tia sogro sogra cunhado cunhada primo prima
    namorado namorada noivo noiva chefe patrao patroa colega vizinho vizinha sindico secretaria empresa
  ].freeze
  # Short names that are not the beginning of the full one ("Rafa" already is).
  NICKNAMES = {
    'bia' => %w[beatriz], 'nanda' => %w[fernanda], 'nando' => %w[fernando], 'ze' => %w[jose], 'chico' => %w[francisco], 'beto' => %w[roberto alberto],
    'toninho' => %w[antonio], 'tonho' => %w[antonio], 'malu' => %w[maria], 'gabi' => %w[gabriela gabriele], 'duda' => %w[eduarda eduardo],
    'mila' => %w[camila], 'bel' => %w[isabel isabela], 'lipe' => %w[felipe], 'guga' => %w[gustavo], 'tiao' => %w[sebastiao], 'cida' => %w[aparecida],
    'fafa' => %w[fabiana fatima], 'lena' => %w[helena madalena], 'tina' => %w[cristina], 'dudu' => %w[eduardo], 'teo' => %w[teodoro mateus],
    'ju' => %w[juliana julia julio juliano], 'lu' => %w[luciana luiza luisa lucia lucas luis luiz], 'fe' => %w[fernanda felipe fernando],
    'edu' => %w[eduardo eduarda], 'leo' => %w[leonardo leandro leonel], 'gui' => %w[guilherme], 'isa' => %w[isabel isabela isadora],
    'dri' => %w[adriana adriano], 'ale' => %w[alessandra alessandro alexandre alexandra], 'vic' => %w[victor victoria], 'gil' => %w[gilberto gilson gilmar],
    'nat' => %w[natalia], 'bru' => %w[bruna bruno], 'luis' => %w[luiz],
    'gu' => %w[gustavo], 'le' => %w[leticia leandro leonardo], 'ka' => %w[karina karen carolina], 'vi' => %w[vitoria vinicius], 'ro' => %w[rodrigo rosana]
  }.freeze
  COMPOUND = %w[maria ana jose joao luiz luis antonio carlos pedro paulo marco].freeze
  MAX_TEXT = 120

  Place = Struct.new(:city, :state)

  module_function

  def plain(text)
    Rotta::LinkedQuotes.plain(text.to_s.first(MAX_TEXT))
  end

  # The same mobile, digit by digit. Eight digits alone may be a landline of
  # somebody else.
  def same_phone?(said, known)
    one, other = [said, known].map { |text| text.to_s.split('@').first.to_s.gsub(/\D/, '').sub(/\A55(?=\d{10,11}\z)/, '').sub(/\A0+/, '') }
    one.length == 11 && one == other
  end

  # "(11) 90000-1101", "+55 011 9...", a wa.me link. Area code + eight digits,
  # as RottaHub::PhoneKey; nil when a digit is missing or there are two numbers.
  def phone_key(text)
    digits = text.to_s.first(MAX_TEXT).split('@').first.to_s.gsub(/\D/, '')
    digits = digits[2..] if digits.length >= 12 && digits.start_with?('55')
    digits = digits.sub(/\A0+/, '')
    key = RottaHub::PhoneKey.for_hub(digits)
    key if key&.match?(/\A[1-9][1-9]/)
  end

  # ---------- name

  def name_words(name)
    plain(name).split - NAME_NOISE
  end

  # `known`: every name the company has for the person.
  def name?(said, known)
    words = name_words(said)
    return false if words.empty?

    known.any? { |name| same_person?(words, name_words(name)) }
  end

  # The first name must be right: the surname is also of the husband who gives
  # his own. "Lourdes" is enough for Maria de Lourdes Siqueira.
  def same_person?(words, known)
    return false if known.empty?

    known.first(COMPOUND.include?(known.first) && known.size > 2 ? 2 : 1).any? { |word| same_word?(words.first, word) }
  end

  # How somebody with this name is called.
  def called(name)
    words = name_words(name).select { |word| word.length >= 3 && !word.match?(/\d/) }
    words.first(COMPOUND.include?(words.first) && words.size > 2 ? 2 : 1)
  end

  def same_word?(said, known)
    return true if said == known
    return true if Array(NICKNAMES[said]).include?(known) || Array(NICKNAMES[known]).include?(said)

    shorter, longer = [said, known].sort_by(&:length)
    return false if shorter.length < 4

    longer.start_with?(shorter) || (shorter.length >= 5 && one_typo?(said, known))
  end

  # ---------- cities

  # "Santo André - SP", "Campinas, São Paulo", "Centro, Osasco/SP". A list of
  # cities is a guess, not an answer: nil.
  def place(text, own: false) # rubocop:disable Metrics/CyclomaticComplexity
    parts = text.to_s.first(MAX_TEXT).gsub(/\([^)]*\)/, ' ').split(%r{\s*[,/;|]\s*|\s+[-–]\s+|(?<=\p{L})-(?=[A-Za-z]{2}\z)}).map { |part| plain(part) }
    parts = parts.reject { |part| part.empty? || part == 'brasil' }
    # A route kept with the whole address: the street never passes for the city.
    parts = parts.reject { |part| part.match?(ADDRESS) } if own
    return if parts.empty?

    state = nil
    while parts.size > 1 && state_code(parts.last)
      state = state_code(parts.pop)
    end
    return if parts.size > 1 && !own

    city, glued = split_state(parts.last)
    city = full_city(city)
    Place.new(city, state || glued) if city.length >= 3
  end

  def state_code(text)
    STATES.key?(text) ? text : STATES.key(text)
  end

  # "santo andre sp"
  def split_state(city)
    match = city.match(/\A(.{3,}) ([a-z]{2})\z/)
    match && STATES.key?(match[2]) ? [match[1], match[2]] : [city, nil]
  end

  def full_city(city)
    city = city.sub(/\A(?:cidade de|em|de|do|da) (?=.{3})/, '').sub(/\Asto /, 'santo ').sub(/\Asta /, 'santa ').sub(/\As /, 'sao ')
    CITY_NAMES.fetch(city, city)
  end

  # :same, :typo, :other, or nil when one of them is unknown.
  def compare_places(said, known)
    return if said.nil? || known.nil?
    return :other if said.state && known.state && said.state != known.state
    return :same if said.city == known.city

    said.city.length >= 6 && one_typo?(said.city, known.city) ? :typo : :other
  end

  # One letter changed, missing, added, or two neighbours swapped.
  def one_typo?(left, right)
    return false if (left.length - right.length).abs > 1

    short, long = [left, right].sort_by(&:length)
    at = short.chars.each_index.find { |i| short[i] != long[i] } || short.length
    return short[at..] == long[(at + 1)..] if short.length != long.length

    short[(at + 1)..] == long[(at + 1)..] ||
      (short[at] == long[at + 1] && short[at + 1] == long[at] && short[(at + 2)..] == long[(at + 2)..])
  end

  # ---------- days

  # Every exact day of a text, as [year or nil, month, day]. "janeiro" is none.
  def days(text)
    raw = text.to_s.first(MAX_TEXT)
    found = raw.scan(/\b(\d{4})-(\d{2})-(\d{2})\b/).map { |year, month, day| [year.to_i, month.to_i, day.to_i] }
    raw = raw.gsub(/\b\d{4}-\d{2}-\d{2}\b/, ' ')
    found += raw.scan(%r{(?<![\d/])(\d{1,2})[/.-](\d{1,2})(?:[/.-](\d{4}|\d{2}))?(?![\d/])}).map { |day, month, year| [full_year(year), month.to_i, day.to_i] }
    found += plain(raw).scan(/\b(\d{1,2})o? (?:de |do )?(#{MONTHS.join('|')})(?: (?:de |do )?(\d{4}))?/).map do |day, month, year|
      [full_year(year), MONTHS.index(month) + 1, day.to_i]
    end
    found.select { |year, month, day| Date.valid_date?(year || 2028, month, day) }.uniq
  end

  # A day without the year is the next one.
  def next_day(from, month, day)
    (from.year..from.year + 8).each { |year| return Date.new(year, month, day) if Date.valid_date?(year, month, day) && Date.new(year, month, day) >= from }
  end

  def full_year(year)
    return if year.nil?

    year.length == 2 ? 2000 + year.to_i : year.to_i
  end

  # `known`: days as above; `ranges`: [first Date, last Date] of the pickup.
  # true, false, or nil when there is nothing to compare.
  def same_day?(said, known, ranges)
    return if said.empty? || (known.empty? && ranges.empty?)
    # Two days in one answer is a guess.
    return false if said.size > 1

    year, month, day = said.first
    known.any? { |y, m, d| [m, d] == [month, day] && (year.nil? || y.nil? || y == year) } ||
      ranges.any? { |from, to| in_range?(from, to, year, month, day) }
  end

  def in_range?(from, to, year, month, day)
    [from.year, to.year].uniq.any? do |candidate|
      next false if (year && year != candidate) || !Date.valid_date?(candidate, month, day)

      Date.new(candidate, month, day).between?(from, to)
    end
  end
end
