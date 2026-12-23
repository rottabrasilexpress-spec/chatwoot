# A conversation that was erased leaves nothing in the calendar's record. The
# chat's table did it by itself; Supabase does not know the conversations.
class Rotta::Calendar::Sweep
  # More than this at once is a mistake, not a clean-up.
  LIMIT = 60

  def self.call(store: Rotta::Calendar::Store.new)
    return 0 unless Rotta::Calendar::Transfer.done?

    ids = store.ids
    gone = ids - Conversation.where(id: ids).pluck(:id)
    return 0 if gone.empty?
    return warn_about(gone, ids) if gone.size > LIMIT || (ids.size > 8 && gone.size > ids.size / 2)

    store.delete(gone)
    gone.size
  end

  def self.warn_about(gone, ids)
    Rails.logger.error("[Rotta::Calendar] sweep refused: #{gone.size} of #{ids.size} conversations not found")
    0
  end
end
