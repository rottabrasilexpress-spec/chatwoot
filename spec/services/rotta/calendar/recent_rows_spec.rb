require 'rails_helper'

RSpec.describe Rotta::Calendar::RecentRows do
  let(:row) { { 'conversation_id' => 7, 'helpers' => {}, 'version' => 1 } }

  before { described_class.forget! }

  it 'asks once, also for a row that does not exist, until something changes' do
    asked = []
    read = -> { described_class.fetch([7, 8]) { |ids| asked << ids && { 7 => row } } }

    2.times { expect(read.call).to eq(7 => row) }
    expect(asked).to eq([[7, 8]])

    described_class.forget!
    read.call
    expect(asked.size).to eq(2)
  end

  it 'asks only for what it does not have' do
    described_class.fetch([7]) { { 7 => row } }
    described_class.fetch([7, 9]) { |ids| expect(ids).to eq([9]) && {} }
  end

  it 'asks every time without Redis' do
    allow(Redis::Alfred).to receive(:get).and_raise(Redis::CannotConnectError)
    2.times { expect(described_class.fetch([7]) { { 7 => row } }).to eq(7 => row) }
  end

  it 'keeps no failure' do
    expect { described_class.fetch([7]) { raise Rotta::Calendar::Store::Error, 'fora do ar' } }.to raise_error(Rotta::Calendar::Store::Error)
    expect(described_class.fetch([7]) { { 7 => row } }).to eq(7 => row)
  end
end
