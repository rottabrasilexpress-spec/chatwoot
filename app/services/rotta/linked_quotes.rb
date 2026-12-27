# Two people, one move: the wife asked for the quote and the husband came back
# to close it. Rotta::LinkedQuotes finds who asked for the quote, decides in code
# whether it is the same move and keeps the link on both contacts, in
# custom_attributes['rotta_linked_quotes'].
#
# Nothing is ever joined, copied or deleted: the freight, the contract and the
# payments stay with who asked for the quote ('quoted'); the other person
# ('came') only points there. "Desfazer" takes the two marks off.
#
# A phone proves nothing. What belongs to the move is only told after the phone,
# the name and one detail of the move match (Request), or when the team links.
module Rotta::LinkedQuotes
  KEY = 'rotta_linked_quotes'.freeze
  CONFIRMED = 'confirmed'.freeze
  DOUBT = 'doubt'.freeze
  # Why a link waits when one of the two asked for secrecy. It is written on both
  # contacts, so the word does not say it.
  RESERVED = 'reservado'.freeze
  # What the other person of the link did.
  QUOTED = 'quoted'.freeze
  CAME = 'came'.freeze
  CLOSED_STAGES = %w[clientes-fechados emitir-contrato].freeze
  FINISHED_STAGE = 'finalizados'.freeze

  module_function

  def plain(text)
    I18n.transliterate(text.to_s).downcase.gsub(/[^a-z0-9]+/, ' ').strip
  end

  def stage_of(label)
    plain(label).tr(' ', '-').sub(/\A\d+-/, '')
  end

  def first_name(contact)
    name = display_name(contact)[/\p{L}[\p{L}'-]+/].to_s
    name == name.upcase ? name.capitalize : name
  end

  # The name on the chat, without the pickup date that closed clients carry.
  def display_name(contact)
    contact.name.to_s.sub(RottaPickup::LEGACY_SUFFIX, '').squish
  end

  # "esposa" => "a esposa". Free text of the client: letters only, and nil when
  # it is not a word of kinship or work.
  def kinship(relation)
    word = relation.to_s.downcase[/\A[\p{L} -]{3,30}\z/].to_s.squish.sub(/\A(?:o|a|meu|minha|seu|sua) /, '')
    return if word.empty?

    female = word.match?(/a\z|\A(?:mãe|mae|irmã|mulher)\z/) && !word.match?(/\A(?:colega|motorista)\z/)
    "#{female ? 'a' : 'o'} #{word}"
  end
end
