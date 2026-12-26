# What the team typed in "Perfil da mudança" is kept until the conversation
# says something newer about that field (rule of 22/12/2026).
#
# The AI reads the profile again after every message. Before this rule it could
# put back an address or a value the team had just corrected by hand, because
# the old one was still written in the conversation. Each typed field now keeps
# the time it was typed, by the server's clock, in the contact's
# "rotta_profile_typed" attribute, and the reading only replaces it with a
# message written after that.
module Rotta::TypedProfile
  PROFILE_KEY = 'rotta_move_profile'.freeze
  TIMES_KEY = 'rotta_profile_typed'.freeze
  # Sent by the profile form next to the profile: the names of the fields the
  # person changed. It is never stored.
  INPUT_KEY = 'rotta_profile_typed_now'.freeze
  FIELDS = %w[
    origin destination origin_address destination_address move_date collection_window budget_value driver_value
    driver_value_helpers
    items observations helpers_origin helpers_destination assembly_items disassembly_items
  ].freeze

  module_function

  # The contact's custom attributes after a save of the form. Only the fields
  # the person changed are written: the others may have been brought up to date
  # by the AI while the form was open.
  def merge(current, incoming, now: Time.current)
    current = current.to_h.deep_stringify_keys
    incoming = incoming.to_h.deep_stringify_keys
    typed = Array(incoming.delete(INPUT_KEY)).map(&:to_s) & FIELDS
    sent = incoming.delete(PROFILE_KEY)
    merged = current.merge(incoming)
    return merged if typed.empty? || !sent.is_a?(Hash)

    merged[PROFILE_KEY] = hash_at(current, PROFILE_KEY).merge(sent.slice(*typed))
    stamp(merged, typed, now: now)
  end

  # Marks fields as typed by the team now.
  def stamp(attributes, fields, now: Time.current)
    fields = fields.map(&:to_s) & FIELDS
    return attributes if fields.empty?

    attributes.merge(TIMES_KEY => hash_at(attributes, TIMES_KEY).merge(fields.index_with { now.utc.iso8601 }))
  end

  def times(attributes)
    hash_at(attributes.to_h, TIMES_KEY).filter_map { |field, value| (time = parse(value)) && [field, time] }.to_h
  end

  # Whether the typed value stays, given when the message the AI quotes was
  # written. Without a known message time the team's value stays.
  def holds?(typed_at, message_time)
    return false if typed_at.nil?

    written = parse(message_time)
    written.nil? || written <= typed_at
  end

  def parse(value)
    value.is_a?(Time) ? value : Time.zone.parse(value.to_s)
  rescue ArgumentError
    nil
  end

  def hash_at(attributes, key)
    value = attributes[key]
    value.is_a?(Hash) ? value.deep_stringify_keys : {}
  end
end
