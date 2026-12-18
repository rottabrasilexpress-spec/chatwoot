# Liga as fotos do chat aos moveis da montagem depois que o perfil muda.
class Rotta::AssemblyPhotoLinkJob < ApplicationJob
  queue_as :low

  def perform(conversation_id)
    conversation = Conversation.find_by(id: conversation_id)
    RottaHub::AssemblyPhotoLinker.new(conversation).call if conversation
  end
end
