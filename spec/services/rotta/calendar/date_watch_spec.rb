require 'rails_helper'

RSpec.describe Rotta::Calendar::DateWatch do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:today) { RottaPickup.today }
  let(:wanted) { today + 9 }
  let(:said) { "Coleta dia #{wanted.strftime('%d/%m')}" }

  before do
    create(:label, account: account, title: 'clientes-fechados')
    conversation.update_labels(['clientes-fechados'])
    RottaPickup.save_for!(conversation, starts_on: (today + 5).iso8601, ends_on: nil, delivery_on: (today + 12).iso8601)
  end

  def say(text, by: :team)
    team = { message_type: :outgoing, content_attributes: { uazapi_track_source: 'chatwoot-human' } }
    create(:message, conversation: conversation, account: account, content: text, **(by == :team ? team : { message_type: :incoming }))
  end

  def read(message, **event)
    found = { kind: 'pickup', clear: true, status: 'agreed', date: wanted, until: nil, message_id: message.id, team_message_id: nil,
              quote: message.content, confidence: 0.95 }.merge(event)
    described_class.new(conversation, reader: instance_double(Rotta::Calendar::DateReader, read: [found])).call
  end

  it 'moves the pickup when the team states another day' do
    expect(read(say(said))[:changed]).to eq(['pickup'])
    expect(conversation.reload.rotta_pickup.starts_on).to eq(wanted)
    expect(conversation.rotta_move_plan.date_log.last).to include('source' => 'ai', 'quote' => said)
  end

  it 'only suggests what the client asked for alone' do
    read(say(said, by: :client), status: 'asked')
    expect(conversation.reload.rotta_pickup.starts_on).to eq(today + 5)
    expect(conversation.rotta_move_plan.requests['pickup']).to include('date' => wanted.iso8601, 'reason' => 'pedido')
  end

  it 'ignores a day that nobody wrote' do
    expect(read(say('Combinado, obrigado'), quote: 'dia 9')[:changed]).to be_empty
  end
end
