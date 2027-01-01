# A client wrote, or started to need a person: the notice on the phone of who
# installed the chat. See Rotta::PhonePush.
class Rotta::PhonePushJob < ApplicationJob
  queue_as :default

  def perform(kind, id)
    case kind
    when 'message'
      message = Message.find_by(id: id)
      Rotta::PhonePush.new.message(message) if message
    when 'person'
      conversation = Conversation.find_by(id: id)
      Rotta::PhonePush.new.person(conversation) if conversation
    when 'report'
      Rotta::PhonePush.new.report(id)
    end
  end
end
