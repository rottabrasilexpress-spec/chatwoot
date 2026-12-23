require 'rails_helper'

RSpec.describe Rotta::Calendar::DateWatch do
  let(:account) { create(:account) }
  let(:conversation) { create(:conversation, account: account) }
  let(:today) { RottaPickup.today }
  let(:wanted) { today + 9 }
  let(:said) { "Coleta dia #{wanted.strftime('%d/%m')}" }

  before do
    allow(Rotta::Calendar::Store).to receive(:new).and_return(FakeCalendarStore.new)
    create(:label, account: account, title: 'clientes-fechados')
    conversation.update_labels(['clientes-fechados'])
    RottaPickup.save_for!(conversation, starts_on: (today + 5).iso8601, ends_on: nil, delivery_on: (today + 12).iso8601)
  end

  def plan
    RottaMovePlan.find(conversation)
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
    expect(plan.date_log.last).to include('source' => 'ai', 'quote' => said)
  end

  it 'only suggests what the client asked for alone' do
    read(say(said, by: :client), status: 'asked')
    expect(conversation.reload.rotta_pickup.starts_on).to eq(today + 5)
    expect(plan.requests['pickup']).to include('date' => wanted.iso8601, 'reason' => 'pedido')
  end

  it 'moves the delivery to the day the team says it was delivered, and stops asking' do
    RottaPickup.save_for!(conversation, starts_on: (today - 3).iso8601, ends_on: nil, delivery_on: (today + 4).iso8601)
    result = read(say('Entregue'), kind: 'delivery', status: 'done', date: today)

    expect(result[:changed]).to eq(['delivery'])
    expect(conversation.reload.rotta_pickup.delivery_on).to eq(today)
    expect(plan).to be_done('delivery', today)
    expect(plan.date_log.last).to include('done' => true)
  end

  it 'asks a person when only the client tells it arrived' do
    RottaPickup.save_for!(conversation, starts_on: (today - 3).iso8601, ends_on: nil, delivery_on: (today + 4).iso8601)
    read(say('Estão descarregando', by: :client), kind: 'delivery', status: 'done', date: today)

    expect(conversation.reload.rotta_pickup.delivery_on).to eq(today + 4)
    expect(plan.requests['delivery']).to include('reason' => 'feita', 'said_by' => 'cliente')
  end

  it 'takes the thanks after the delivery day as the end, and never before it' do
    RottaPickup.save_for!(conversation, starts_on: (today - 9).iso8601, ends_on: nil, delivery_on: (today - 2).iso8601)
    thanks = say('Obrigada por tudo, super recomendo!', by: :client)
    expect(described_class.goodbye?(conversation.reload, thanks.content)).to be(true)
    read(thanks, kind: 'delivery', status: 'thanked', date: today - 2)
    expect(plan).to be_done('delivery', today - 2)

    RottaPickup.save_for!(conversation, starts_on: (today - 9).iso8601, ends_on: nil, delivery_on: (today + 2).iso8601)
    expect(described_class.goodbye?(conversation.reload, thanks.content)).to be(false)
    read(thanks, kind: 'delivery', status: 'thanked', date: today + 2)
    expect(plan).not_to be_done('delivery', today + 2)
  end

  it 'does not close a delivery that came with a complaint' do
    RottaPickup.save_for!(conversation, starts_on: (today - 9).iso8601, ends_on: nil, delivery_on: (today - 2).iso8601)
    read(say('Obrigada, mas chegou uma caixa quebrada', by: :client), kind: 'delivery', status: 'thanked', date: today - 2)
    expect(plan&.done?('delivery', today - 2)).to be_falsey
  end

  it 'knows the team on the phone from the assistant' do
    sides = { 'A1B2C3' => {}, '3EB0D4' => { 'uazapi_was_sent_by_api' => true } }.map do |source_id, attributes|
      message = create(:message, conversation: conversation, account: account, message_type: :outgoing, content: 'oi',
                                 source_id: source_id, content_attributes: attributes)
      described_class.side_of(message, 'oi')
    end
    expect(sides).to eq(%w[equipe assistente])
  end

  it 'takes the day from what was said in a voice note' do
    message = create(:message, conversation: conversation, account: account, message_type: :outgoing, content: nil,
                               content_attributes: { uazapi_track_source: 'chatwoot-human' })
    message.attachments.create!(account_id: account.id, file_type: :audio, meta: { 'rotta_transcript' => said })

    expect(read(message, quote: said)[:changed]).to eq(['pickup'])
    expect(plan.date_log.last).to include('audio' => true)
  end

  it 'ignores a day that nobody wrote' do
    expect(read(say('Combinado, obrigado'), quote: 'dia 9')[:changed]).to be_empty
  end
end
