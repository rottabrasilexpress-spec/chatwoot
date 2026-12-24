require 'rails_helper'

RSpec.describe Rotta::Calendar::Outcome do
  around { |example| travel_to(Time.zone.parse('2026-12-23T18:00:00Z')) { example.run } }

  def outcome(starts_on, delivery_on, done: {}, finished: false)
    days = done.transform_values { |day| Date.iso8601(day) }
    pickup = RottaPickup.new(starts_on: starts_on, delivery_on: delivery_on)
    plan = instance_double(RottaMovePlan)
    allow(plan).to receive(:done?) { |kind, day| days[kind] == day }
    described_class.new(pickup: pickup, delivery_on: pickup.delivery_on, plan: plan, finished: finished)
  end

  it 'does not cross out a move that is still on the road' do
    expect(outcome('2026-12-22', '2026-12-26')).to have_attributes(to_h: { 'pickup' => nil, 'delivery' => nil }, over?: false)
    collected = outcome('2026-12-22', '2026-12-26', done: { 'pickup' => '2026-12-22' })
    expect(collected).to have_attributes(to_h: { 'pickup' => 'said', 'delivery' => nil }, over?: false)
  end

  it 'waits for somebody to say it when only the day has passed' do
    expect(outcome('2026-12-14', '2026-12-18')).to have_attributes(to_h: { 'pickup' => nil, 'delivery' => nil }, over?: false)
  end

  it 'is over once delivered or in Finalizados after its day' do
    delivered = outcome('2026-12-14', '2026-12-18', done: { 'delivery' => '2026-12-18' })
    expect(delivered).to have_attributes(to_h: { 'pickup' => 'delivered', 'delivery' => 'said' }, over?: true)
    expect(outcome('2026-12-14', '2026-12-18', finished: true)).to have_attributes(over?: true)
    expect(outcome('2026-12-19', '2026-12-26', finished: true)).to have_attributes(over?: false)
  end

  it 'gives a finished move without a delivery day some time on the road' do
    expect(outcome('2026-12-21', nil, finished: true)).to have_attributes(over?: false)
    expect(outcome('2026-11-30', nil, finished: true)).to have_attributes(over?: true)
  end
end
