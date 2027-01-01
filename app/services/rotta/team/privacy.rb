# Nobody sees when the master is here: not the online list, not the card that goes
# with each conversation, not "typing...". The master keeps seeing everybody, and
# himself. Only what other people receive changes: who is really online is still
# what the chat uses to hand out conversations and to decide who gets an e-mail.
module Rotta::Team::Privacy
  module_function

  def hide_from?(viewer)
    !(viewer.is_a?(User) && viewer.id == Rotta::Team::MASTER_ID)
  end

  # The list of who is online, as this person may receive it.
  def visible(users, viewer)
    return users unless hide_from?(viewer)

    users.reject { |id, _status| id.to_i == Rotta::Team::MASTER_ID }
  end

  module Room
    private

    def broadcast_presence
      return if @current_account.blank?

      users = ::OnlineStatusTracker.get_available_users(@current_account.id)
      data = { account_id: @current_account.id, users: Rotta::Team::Privacy.visible(users, @current_user) }
      data[:contacts] = ::OnlineStatusTracker.get_available_contacts(@current_account.id) if @current_user.is_a? User
      ActionCable.server.broadcast(pubsub_token, { event: 'presence.update', data: data })
    end
  end

  module Membership
    def availability_status
      return 'offline' if user_id == Rotta::Team::MASTER_ID && Rotta::Team::Privacy.hide_from?(Current.user)

      super
    end
  end

  # This card goes to everybody at once, so it never carries the master's status,
  # even when he is the one acting.
  module Card
    def push_event_data
      return super unless id == Rotta::Team::MASTER_ID

      super.merge(availability_status: 'offline')
    end
  end

  # Only the master changes the master's account, and nobody removes it, not even
  # outside the screens. Jobs and the sign-in itself have no person behind them.
  module Owner
    extend ActiveSupport::Concern
    FREE = %w[active_at updated_at].freeze

    included do
      before_destroy :rotta_owner_stays, prepend: true
      before_update :rotta_owner_only
    end

    private

    def rotta_owner?
      (is_a?(User) ? id : user_id) == Rotta::Team::MASTER_ID
    end

    def rotta_owner_stays
      return unless rotta_owner?

      errors.add(:base, 'A conta do master não pode ser removida.')
      throw :abort
    end

    def rotta_owner_only
      return unless rotta_owner? && Current.user.is_a?(User) && Current.user.id != Rotta::Team::MASTER_ID
      return if (changed - FREE).empty?

      errors.add(:base, 'Só o master muda a própria conta.')
      throw :abort
    end
  end

  # The customer's side still gets "typing...", the team does not.
  module Typing
    private

    def typing_event_listener_tokens(account, conversation, user)
      return super unless user.is_a?(User) && user.id == Rotta::Team::MASTER_ID

      [conversation.contact_inbox.pubsub_token]
    end
  end
end
