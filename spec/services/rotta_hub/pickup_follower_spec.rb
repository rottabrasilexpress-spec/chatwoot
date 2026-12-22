require 'rails_helper'

RSpec.describe RottaHub::PickupFollower do
  let!(:account) { create(:account) }
  let!(:inbox) { create(:inbox, account: account) }
  let!(:contact) { create(:contact, account: account, name: 'Gleidiane', phone_number: '+5568999685033') }
  let!(:conversation) { create(:conversation, account: account, inbox: inbox, contact: contact) }
  let(:old_day) { RottaPickup.today + 16 }
  let(:new_day) { old_day + 2 }

  before do
    create(:label, account: account, title: 'clientes-fechados')
    RottaPickup.save_for!(conversation, starts_on: old_day.iso8601, delivery_on: (old_day + 7).iso8601)
    conversation.update_labels(%w[clientes-fechados])
  end

  def follow(from: old_day, to: new_day)
    dates = [from, to].map { |day| { 'collection_date' => day&.iso8601, 'delivery_date' => day && (day + 7).iso8601 } }
    described_class.new(contact.reload, *dates).follow!
  end

  it 'moves the dates the chat showed from the hub and says so in the timeline' do
    follow

    expect(conversation.reload.rotta_pickup).to have_attributes(starts_on: new_day, delivery_on: new_day + 7)
    expect(contact.reload.name).to eq("Gleidiane #{new_day.strftime('%d/%m/%Y')}")
    expect(conversation.messages.activity.last.content).to include("Coleta agora em #{new_day.strftime('%d/%m/%Y')}")
  end

  it 'keeps a date an agent chose apart from the hub' do
    RottaPickup.save_for!(conversation, starts_on: (old_day + 1).iso8601)

    expect(follow).to be_nil
    expect(conversation.reload.rotta_pickup.starts_on).to eq(old_day + 1)
  end

  it 'ignores a day in the past or a freight without a day' do
    expect(follow(to: RottaPickup.today - 1)).to be_nil
    expect(follow(to: nil)).to be_nil
    expect(conversation.reload.rotta_pickup.starts_on).to eq(old_day)
  end
end
