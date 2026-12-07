module RottaAiStatus
  # The WhatsApp chat of a conversation, as the assistant in n8n names it
  # ("5511999999999@s.whatsapp.net"). nil when the conversation is not on
  # WhatsApp.
  module RemoteJid
    module_function

    def for(conversation)
      channel_type = conversation.inbox&.channel_type
      return unless %w[Channel::Whatsapp Channel::Api].include?(channel_type)

      source_id = conversation.contact_inbox&.source_id.to_s.strip
      return source_id if source_id.match?(/\A\d{10,20}@(s\.whatsapp\.net|g\.us|lid)\z/i)

      # The UAZAPI inbox is Channel::Api. Its source_id is commonly an internal
      # UUID; the contact phone is the WhatsApp recipient, as in SendOnApiService.
      candidates = channel_type == 'Channel::Api' ? [conversation.contact&.phone_number, source_id] : [source_id]
      candidates.each do |candidate|
        next unless candidate.to_s.match?(/\A\+?[\d\s().-]+\z/)

        digits = candidate.gsub(/\D/, '')
        return "#{digits}@s.whatsapp.net" if digits.length.between?(10, 15)
      end

      nil
    end
  end
end
