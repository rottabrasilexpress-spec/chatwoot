require 'rails_helper'

RSpec.describe Rotta::Calendar::Sweep do
  let(:store) { FakeCalendarStore.new }
  let(:conversation) { create(:conversation) }
  let(:today) { RottaPickup.today }

  before do
    allow(Rotta::Calendar::Store).to receive(:new).and_return(store)
    allow(Rotta::Calendar::Transfer).to receive(:done?).and_return(true)
    store.insert([RottaMovePlan.blank_row(conversation.id)])
  end

  def deliver_on(day)
    RottaPickup.find_or_initialize_by(conversation: conversation).update!(starts_on: day - 5, delivery_on: day)
  end

  it 'keeps a move until two months after its delivery' do
    deliver_on(today - 2.months)
    expect { described_class.call }.not_to change(store, :ids)
    deliver_on(today - 2.months - 1)
    expect(described_class.call).to eq(1)
    expect(store.ids).to be_empty
    expect(Conversation.exists?(conversation.id)).to be(true)
  end

  it 'lets go of erased conversations, unless too many vanished at once' do
    store.insert([RottaMovePlan.blank_row(0)])
    expect(described_class.call).to eq(1)
    store.insert((-20..-1).map { |id| RottaMovePlan.blank_row(id) })
    expect(described_class.call).to eq(0)
  end
end
