# Keeps the calendar's record from growing for ever: what was kept about a move
# goes away when the move leaves the calendar (RottaPickup.over) or when its
# conversation was erased. The dates and the conversation itself are not touched.
class Rotta::Calendar::Sweep
  # More erased conversations than this at once is a mistake, not a clean-up.
  LIMIT = 60

  def self.call(store: Rotta::Calendar::Store.new)
    return 0 unless Rotta::Calendar::Store.configured?

    ids = store.ids
    there = Conversation.where(id: ids).pluck(:id)
    leaving = erased(ids, there) | RottaPickup.over.where(conversation_id: there).pluck(:conversation_id)
    store.delete(leaving) if leaving.any?
    leaving.size
  end

  def self.erased(ids, there)
    gone = ids - there
    return gone if gone.size <= LIMIT && (ids.size <= 8 || gone.size <= ids.size / 2)

    Rails.logger.error("[Rotta::Calendar] sweep refused: #{gone.size} of #{ids.size} conversations not found")
    []
  end
  private_class_method :erased
end
