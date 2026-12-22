require 'rails_helper'

RSpec.describe Rotta::TypedProfile do
  let(:now) { Time.zone.parse('2026-12-22T13:00:00Z') }
  let(:stored) { { 'other' => 1, 'rotta_move_profile' => { 'origin' => 'A - SP', 'budget_value' => 'R$ 5.000' } } }

  it 'writes only the fields the person typed, with the time' do
    sent = { 'rotta_move_profile' => { 'origin' => 'stale', 'budget_value' => 'R$ 7.700' }, 'rotta_profile_typed_now' => %w[budget_value nope] }

    expect(described_class.merge(stored, sent, now: now)).to eq(
      'other' => 1,
      'rotta_move_profile' => { 'origin' => 'A - SP', 'budget_value' => 'R$ 7.700' },
      'rotta_profile_typed' => { 'budget_value' => '2026-12-22T13:00:00Z' }
    )
  end

  it 'holds the typed value until a newer message' do
    expect(described_class.holds?(now, '2026-12-22T12:00:00Z')).to be(true)
    expect(described_class.holds?(now, '2026-12-22T13:00:00Z')).to be(true)
    expect(described_class.holds?(now, '2026-12-22T13:00:01Z')).to be(false)
    expect(described_class.holds?(now, nil)).to be(true)
    expect(described_class.holds?(nil, '2026-12-22T12:00:00Z')).to be(false)
  end

  it 'ignores times it cannot read' do
    expect(described_class.times('rotta_profile_typed' => { 'origin' => 'xx', 'items' => now.iso8601 }).keys).to eq(['items'])
  end
end
