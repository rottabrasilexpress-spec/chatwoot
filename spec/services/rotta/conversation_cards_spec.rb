require 'rails_helper'

RSpec.describe Rotta::ConversationCards do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :administrator) }
  let(:inbox) { create(:inbox, account: account) }

  def conversation_with(*messages, **attributes)
    create(:conversation, account: account, inbox: inbox, **attributes).tap do |conversation|
      messages.each { |message| create(:message, account: account, inbox: inbox, conversation: conversation, **message) }
    end
  end

  it 'reads the latest message and the unread count as each conversation would' do
    list = [
      conversation_with,
      conversation_with({ message_type: :incoming, created_at: 3.minutes.ago }, { message_type: :outgoing, sender: agent, created_at: 2.minutes.ago },
                        { message_type: :activity, created_at: 1.minute.ago }),
      conversation_with({ message_type: :incoming, created_at: 3.minutes.ago }, { message_type: :incoming, created_at: 1.minute.ago },
                        agent_last_seen_at: 2.minutes.ago),
      conversation_with(*Array.new(12) { { message_type: :incoming } })
    ]
    alone = list.map { |item| Conversation.find(item.id) }
    together = list.map { |item| Conversation.find(item.id) }
    described_class.prepare(together)

    together.zip(alone).each do |card, plain|
      latest = plain.messages.where(account_id: account.id).non_activity_messages.first
      expect(card.rotta_card.latest_message&.agent_push_event_data).to eq(latest&.agent_push_event_data)
      expect(card.unread_incoming_message_count).to eq(plain.unread_incoming_message_count)
    end
    expect(together.map(&:unread_incoming_message_count)).to eq([0, 1, 1, 10])
  end

  it 'leaves the cards to be read one by one when it fails' do
    conversation = conversation_with({ message_type: :incoming })
    allow(Message).to receive(:find_by_sql).and_raise(ActiveRecord::StatementInvalid)

    expect { described_class.prepare([conversation]) }.not_to raise_error
    expect(conversation.rotta_card).to be_nil
    expect(conversation.unread_incoming_message_count).to eq(1)
  end
end
