# "Lembrar depois": a notice goes quiet only for the person who clicked.
class Rotta::Calendar::Snooze
  def initialize(account, user)
    @account = account
    @user = user
  end

  def set(notice, conversation_id, time)
    Redis::Alfred.set(key(notice, conversation_id), '1', ex: time.to_i)
  end

  def on?(notice, conversation_id)
    Redis::Alfred.get(key(notice, conversation_id)).present?
  end

  private

  def key(notice, conversation_id)
    "rotta_calendar:snooze:#{@account.id}:#{@user.id}:#{conversation_id}:#{notice}"
  end
end
