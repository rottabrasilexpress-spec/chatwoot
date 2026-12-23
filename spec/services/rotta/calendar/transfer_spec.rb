require 'rails_helper'

RSpec.describe Rotta::Calendar::Transfer do
  let(:conversation) { create(:conversation) }
  let(:hired) { { 'origin' => { 'count' => 2, 'by' => 'Kelvin' } } }
  let(:rows) { {} }
  let(:store) do
    instance_double(Rotta::Calendar::Store, rows: rows).tap do |double|
      allow(double).to receive(:insert) { |items, **| items.each { |item| rows[item['conversation_id']] = item.merge('version' => 0) } }
    end
  end

  before do
    allow(Rotta::Calendar::Store).to receive_messages(configured?: true, new: store)
    RottaMovePlan.for(conversation).change! { { helpers: hired } }
  end

  it 'starts using Supabase only after every row was compared' do
    expect(described_class.call).to eq(1)
    expect(described_class).to be_done
    expect(RottaMovePlan.find(conversation).helpers).to eq(hired)
  end

  it 'stays where it was when a row is missing there' do
    allow(store).to receive(:insert)
    expect { described_class.call }.to raise_error(Rotta::Calendar::Store::Error)
    expect(described_class).not_to be_done
    expect(RottaMovePlan.find(conversation).helpers).to eq(hired)
  end

  it 'replaces the copy of an attempt that failed' do
    rows[conversation.id] = RottaMovePlan.blank_row(conversation.id).merge('version' => 0)
    expect(described_class.call).to eq(1)
    expect(store).to have_received(:insert).with(anything, overwrite: true)
    expect(RottaMovePlan.find(conversation).helpers).to eq(hired)
  end

  it 'writes nothing more in the old table afterwards' do
    described_class.call
    expect { Rotta::Calendar::LocalTable.new.insert([RottaMovePlan.blank_row(create(:conversation).id)]) }
      .to raise_error(Rotta::Calendar::Store::Conflict)
  end
end
