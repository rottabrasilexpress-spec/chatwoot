# The line "Sinal pago · R$ 1.252,80 · comprovante lido pela IA" of the
# conversation, put right when the amount in it is not what the client paid
# (29/12/2026: the total was wrong in the hub on the day of the receipt).
module RottaHub
  class PaidCard
    MONEY = /R\$ [\d.]*\d,\d{2}/
    BY_RECEIPT = Notes::PAYMENT_SOURCES['comprovante']
    CARDS = 60

    def initialize(conversation, freight_id)
      @conversation = conversation
      @freight_id = freight_id
    end

    # amounts: { 'sinal' => 1252.8 }. Only the newest card of each parcel, and
    # only one the AI wrote from a receipt.
    def correct!(amounts)
      cards = @conversation.messages.where(message_type: :activity).where("content LIKE 'Hub Rotta · %'").reorder(id: :desc).limit(CARDS).to_a
      amounts.each do |stage, amount|
        card = cards.find { |message| note(message)['stage'] == stage && note(message)['freight_id'] == @freight_id && paid?(message) }
        fix(card, amount) if card && card.content.include?(BY_RECEIPT) && (note(card)['amount'].to_f - amount).abs >= 0.01
      end
    rescue StandardError => e
      Rails.logger.warn("[rotta_hub] paid card conversation=#{@conversation&.display_id}: #{e.class}")
    end

    private

    def note(message)
      message.content_attributes.to_h['rotta_hub'].to_h
    end

    def paid?(message)
      %w[payment_paid payment_reopened].include?(note(message)['kind'])
    end

    def fix(card, amount)
      attributes = card.content_attributes.to_h
      card.update!(content: card.content.sub(MONEY, FreightTotal.brl(amount)),
                   content_attributes: attributes.merge('rotta_hub' => note(card).merge('amount' => amount)))
    end
  end
end
