require 'rails_helper'

RSpec.describe Rotta::OpenRouterCredits do
  let(:http_client) { class_double(HTTParty) }
  let(:service) { described_class.new(http_client: http_client) }

  before do
    [described_class::LAST_KEY, described_class::DAYS_KEY, described_class::LOCK_KEY].each { |key| Redis::Alfred.delete(key) }
    stub_const('ENV', ENV.to_h.merge('OPENROUTER_API_KEY' => 'test-key'))
  end

  def balance(credits, usage)
    instance_double(HTTParty::Response, code: 200, success?: true,
                                        parsed_response: { 'data' => { 'total_credits' => credits, 'total_usage' => usage } })
  end

  def failure(code)
    instance_double(HTTParty::Response, code: code, success?: false, parsed_response: nil)
  end

  it 'shares one reading and reads again when asked or when it is old' do
    allow(http_client).to receive(:get).and_return(balance(365, 347), balance(365, 348), balance(365, 349))

    travel_to(Time.zone.parse('2026-12-23T12:00:00Z')) { expect(service.call).to include(remaining: 18.0, level: 'medium') }
    travel_to(Time.zone.parse('2026-12-23T12:01:00Z')) do
      expect(service.call[:remaining]).to eq(18.0)
      expect(service.call(force: true)).to include(remaining: 17.0, spent_today: 1.0)
      expect(service.call(force: true)[:remaining]).to eq(17.0)
    end
    travel_to(Time.zone.parse('2026-12-23T12:06:00Z')) { expect(service.call[:remaining]).to eq(16.0) }
    expect(http_client).to have_received(:get).exactly(3).times
  end

  it 'measures the pace and colours by the days left' do
    allow(http_client).to receive(:get).and_return(balance(100, 10), balance(100, 12), balance(100, 85), balance(200, 86))

    travel_to(Time.zone.parse('2026-12-20T12:00:00Z')) { expect(service.call).to include(daily_average: nil, level: 'good') }
    travel_to(Time.zone.parse('2026-12-21T12:00:00Z')) { expect(service.call).to include(daily_average: 2.0, days_left: 44.0, level: 'good') }
    travel_to(Time.zone.parse('2026-12-23T12:00:00Z')) { expect(service.call).to include(daily_average: 25.0, days_left: 0.6, level: 'low', spent_today: 73.0) }
    travel_to(Time.zone.parse('2026-12-23T12:10:00Z')) { expect(service.call).to include(remaining: 114.0, level: 'medium') }
  end

  it 'keeps the last reading when OpenRouter fails, and says so' do
    allow(http_client).to receive(:get).and_return(balance(365, 347), failure(500))

    travel_to(Time.zone.parse('2026-12-23T12:00:00Z')) { service.call }
    travel_to(Time.zone.parse('2026-12-23T12:10:00Z')) do
      expect(service.call).to include(remaining: 18.0, updated_at: '2026-12-23T12:00:00Z', error: 'A OpenRouter respondeu com erro 500.')
    end
  end

  it 'sends the amounts only to Kelvin; the others get the percentage' do
    allow(http_client).to receive(:get).and_return(balance(365, 337))
    credits = travel_to(Time.zone.parse('2026-12-23T12:00:00Z')) { service.call }

    expect(credits).to include(remaining: 28.0, percent: 50)
    expect(described_class.for_user(credits, instance_double(User, id: 1))).to eq(credits)
    others = described_class.for_user(credits, instance_double(User, id: 2))
    expect(others).to include(percent: 50, days_left: 7.0)
    expect(others.keys).not_to include(:remaining, :spent_today, :daily_average)
  end

  it 'fails clearly with nothing saved' do
    allow(http_client).to receive(:get).and_return(failure(401))

    expect { service.call }.to raise_error(described_class::Error, /não liberou/)
  end
end
