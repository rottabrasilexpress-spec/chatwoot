# Part of a parcel came in: it stays open, so nothing else would tell the team
# (28/12/2026). One card in the conversation and one notice on every screen,
# whether the AI read the receipt or a person registered the amount.
module RottaHub
  class PartialNotice
    SOURCES = { 'comprovante' => 'comprovante lido pela IA', 'equipe_disse' => 'a equipe confirmou na conversa' }.freeze

    def initialize(conversation, freight_id)
      @conversation = conversation
      @freight_id = freight_id
    end

    # by: the person who registered it, when it was not the AI.
    def tell!(stage:, received:, due:, source: nil, by: nil)
      missing = (due - received).round(2)
      return if @conversation.nil? || !missing.positive?

      how = SOURCES[source] || (by.present? ? "marcado por #{by}" : nil)
      text = ["#{Payments::NAMES[stage]}: entraram #{brl(received)}, faltam #{brl(missing)}", how].compact.join(' · ')
      meta = { 'kind' => 'payment_partial', 'doc' => 'payment', 'state' => 'partial', 'stage' => stage, 'amount' => received,
               'missing' => missing, 'freight_id' => @freight_id }
      @conversation.messages.create!(
        account_id: @conversation.account_id, inbox_id: @conversation.inbox_id, message_type: :activity,
        content: "Hub Rotta · #{text}", content_attributes: { rotta_hub: meta }
      )
      broadcast(text, meta)
    rescue StandardError => e
      Rails.logger.warn("[rotta_hub] partial note conversation=#{@conversation&.display_id}: #{e.class}")
    end

    # The card of an amount that turned out to be of another parcel.
    def take_back!(stage:, received:)
      cards = @conversation.messages.where(message_type: :activity).where("content LIKE 'Hub Rotta · %'").reorder(id: :desc).limit(50)
      cards.select do |message|
        note = message.content_attributes.to_h['rotta_hub'].to_h
        note['kind'] == 'payment_partial' && note['stage'] == stage && note['freight_id'] == @freight_id && note['amount'].to_f == received.to_f
      end.each(&:destroy!)
    rescue StandardError => e
      Rails.logger.warn("[rotta_hub] partial take back conversation=#{@conversation&.display_id}: #{e.class}")
    end

    private

    def broadcast(text, meta)
      contact = @conversation.contact
      ActionCableBroadcastJob.perform_later(
        ["account_#{@conversation.account_id}"], TrailStore::UPDATED_EVENT,
        { account_id: @conversation.account_id, contact_id: contact.id, contact_name: contact.name, conversation_id: @conversation.display_id,
          hub_url: Client.base_url, events: [{ text: text, meta: meta }] }
      )
    end

    def brl(value)
      whole, decimals = format('%.2f', value.to_f).split('.')
      "R$ #{whole.reverse.scan(/\d{1,3}/).join('.').reverse},#{decimals}"
    end
  end
end
