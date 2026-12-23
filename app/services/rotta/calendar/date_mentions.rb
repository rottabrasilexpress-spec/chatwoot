# The days a WhatsApp text in Portuguese can be talking about ("amanhã", "dia 9",
# "28/12", "sexta", "entre 26 e 28 de dezembro"), seen from the day it was sent.
# It decides which messages are worth reading and checks the day the AI answered:
# a day nobody wrote never reaches the calendar.
class Rotta::Calendar::DateMentions
  MONTHS = %w[janeiro fevereiro marco abril maio junho julho agosto setembro outubro novembro dezembro].freeze
  MONTH = /(?:#{MONTHS.join('|')}|#{MONTHS.map { |name| name.first(3) }.join('|')})/
  WEEKDAYS = %w[domingo segunda terca quarta quinta sexta sabado].freeze
  # "8 às 10h", "26 caixas", "3 ajudantes": numbers that are not days.
  NOT_A_DAY = /\s*(?:h\b|hs\b|hora|min\b|minuto|:|%|reais|mil\b|caixa|m3|m2|km\b|kg\b|x\b|ajudante|andar|ite[mn]|move|pessoa|parcela|dias?\b|vezes)/
  DAY = /(?:0?[1-9]|[12]\d|3[01])/
  JOIN = /\s*(?:,|e|ou|a|ao|ate)\s*(?:o\s+)?(?:dia\s+)?/

  SLASHED = %r{(?<![\d/])(#{DAY})\s?/\s?(0?[1-9]|1[0-2])(?:\s?/\s?(\d{4}|\d{2}))?(?![\d/])}
  DOTTED = /(?<![\d.-])(#{DAY})[.-](0?[1-9]|1[0-2])[.-](\d{4}|\d{2})(?![\d])/
  NAMED = /(?<!\d)(?:(#{DAY})#{JOIN})?(#{DAY})\s*(?:de\s+)?(#{MONTH})\b/
  LISTED = /\bdias?\s+(#{DAY}(?!\d)(?:#{JOIN}#{DAY}(?!\d)(?!#{NOT_A_DAY}))*)/
  BETWEEN = /\bentre\s+(?:os?\s+)?(?:dias?\s+)?(#{DAY})#{JOIN}(#{DAY})(?!\d)(?!#{NOT_A_DAY})/
  IN_DAYS = /\b(?:daqui\s+(?:a\s+)?|em\s+)(\d{1,2})\s+dias\b/
  WEEKDAY = /\b(#{WEEKDAYS.join('|')})(?:[\s-]?feira)?\b(?!\s+(?:parcela|via|opcao|vez|mudanca|casa|pessoa|rua|etapa|parte|quinzena|carga|viagem))/
  LOOSE = %r{(?<![\d/.,:$-])(#{DAY})(?![\d/.,:]\d|\d|#{NOT_A_DAY})}

  def self.any?(text, sent_at = Time.current)
    new(text, sent_at).days.any?
  end

  def initialize(text, sent_at)
    @text = I18n.transliterate(text.to_s).downcase
    @from = sent_at.in_time_zone(RottaPickup::TIME_ZONE).to_date
  end

  # loose: a number alone ("pode ser 28?") counts too. Enough to check an answer,
  # never to start a reading.
  def days(loose: false)
    found = written + relative + weekdays
    found += @text.scan(LOOSE).flat_map { |(day)| next_months(day) } if loose
    found.compact.to_set
  end

  private

  def written
    slashed = (@text.scan(SLASHED) + @text.scan(DOTTED)).map { |day, month, year| dated(day, month.to_i, year) }
    named = @text.scan(NAMED).flat_map do |first, last, name|
      month = MONTHS.index { |item| item.start_with?(name.first(3)) } + 1
      [first, last].compact.map { |day| dated(day, month) }
    end
    # "15 de fevereiro" already says the month: it is not also a loose "dia 15".
    rest = @text.gsub(NAMED, ' ')
    listed = rest.scan(LISTED).flat_map { |(list)| list.scan(/\d+/) } + rest.scan(BETWEEN).flatten
    slashed + named + listed.flat_map { |day| next_months(day) }
  end

  def relative
    found = []
    found << @from if @text.match?(/\bhoje\b/)
    found << (@from + 2) if @text.match?(/\bdepois\s+de\s+amanha\b/)
    found << (@from + 1) if @text.gsub(/\bdepois\s+de\s+amanha\b/, '').match?(/\bamanha\b/)
    found + @text.scan(IN_DAYS).map { |(count)| @from + count.to_i }
  end

  # "Sexta" is the next one or, said as "sexta que vem", maybe the one after.
  def weekdays
    @text.scan(WEEKDAY).flat_map do |(name)|
      ahead = (WEEKDAYS.index(name) - @from.wday) % 7
      [ahead, ahead + 7].map { |days| @from + days }
    end
  end

  def dated(day, month, year = nil)
    return valid((year.length == 2 ? 2000 : 0) + year.to_i, month, day.to_i) if year

    [@from.year - 1, @from.year, @from.year + 1].filter_map { |item| valid(item, month, day.to_i) }.find { |date| date >= @from - 45 }
  end

  # "Dia 9" is the next 9th; the one after it covers "dia 9 do mês que vem".
  def next_months(day)
    (0..3).filter_map { |ahead| valid((@from >> ahead).year, (@from >> ahead).month, day.to_i) }.select { |date| date >= @from - 1 }.first(2)
  end

  def valid(year, month, day)
    Date.new(year, month, day) if Date.valid_date?(year, month, day)
  end
end
