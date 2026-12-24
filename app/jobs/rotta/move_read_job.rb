# "Ler a conversa" of the calendar: the last days of a move read again, voice
# notes included. The answer waits in Redis for the screen that asked.
class Rotta::MoveReadJob < ApplicationJob
  queue_as :default

  KEY_PREFIX = 'rotta:move_read:'.freeze
  READING_TTL = 3.minutes.to_i
  RESULT_TTL = 10.minutes.to_i

  # A second click follows the reading already under way.
  def self.start(conversation, days:, dry_run: false, whole: false)
    return if result(conversation).to_h['reading']

    save(conversation.id, { reading: true }, READING_TTL)
    perform_later(conversation.id, days, dry_run, whole)
  end

  def self.result(conversation)
    saved = Redis::Alfred.get("#{KEY_PREFIX}#{conversation.id}")
    saved.present? ? JSON.parse(saved) : nil
  end

  def self.save(conversation_id, value, ttl = RESULT_TTL)
    Redis::Alfred.set("#{KEY_PREFIX}#{conversation_id}", value.to_json, ex: ttl)
  end

  def perform(conversation_id, days, dry_run, whole = false)
    conversation = Conversation.find(conversation_id)
    result = Rotta::Calendar::DateWatch.new(conversation).call(since: days.days.ago, suggest: !dry_run && !whole, dry_run: dry_run, patient: false, whole: whole)
    found = result[:decisions].to_a
    conversation.rotta_pickup&.broadcast_schedule_change if found.any? && !dry_run
    self.class.save(conversation_id, dry_run ? result.merge(dry_run: true) : { found: found.size })
  rescue StandardError => e
    Rails.logger.warn("[Rotta::MoveRead] conversation_id=#{conversation_id} error=#{e.class} #{e.message.to_s.first(120)}")
    self.class.save(conversation_id, { error: e.class.name })
  end
end
