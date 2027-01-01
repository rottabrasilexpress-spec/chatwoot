# The roles of the company ("Equipe") over what the chat already does.
# See Rotta::Team.
Rails.application.config.to_prepare do
  {
    RoomChannel => Rotta::Team::Privacy::Room,
    AccountUser => Rotta::Team::Privacy::Membership,
    User => Rotta::Team::Privacy::Card,
    ActionCableListener => Rotta::Team::Privacy::Typing
  }.each { |target, rule| target.prepend(rule) unless target.ancestors.include?(rule) }

  [User, AccountUser].each do |account|
    account.include(Rotta::Team::Privacy::Owner) unless account.include?(Rotta::Team::Privacy::Owner)
  end

  # Who is not a lead only passes through this door.
  { RoomChannel => Rotta::Team::Gate::Room, ActionCableBroadcastJob => Rotta::Team::Gate::Live,
    Notification::PushNotificationService => Rotta::Team::Gate::Push }.each do |target, rule|
    target.prepend(rule) unless target.ancestors.include?(rule)
  end
  [Api::BaseController, Api::V1::Accounts::Conversations::DirectUploadsController].each do |controller|
    controller.include(Rotta::Team::Gate::Requests) unless controller.ancestors.include?(Rotta::Team::Gate::Requests)
  end

  # What the team does, for who leads it. After the door: what was denied did not happen.
  Api::BaseController.include(Rotta::Team::Activity::Requests) unless Api::BaseController.ancestors.include?(Rotta::Team::Activity::Requests)
  RoomChannel.prepend(Rotta::Team::Activity::Room) unless RoomChannel.ancestors.include?(Rotta::Team::Activity::Room)
end
