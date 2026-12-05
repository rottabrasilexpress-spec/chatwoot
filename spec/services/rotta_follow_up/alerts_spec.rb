require 'rails_helper'

RSpec.describe RottaFollowUp::Alerts do
  # 10:00 in São Paulo, inside the 07:15-21:00 dispatch window.
  let(:now) { Time.zone.parse('2026-12-05T13:00:00Z') }
  let(:healthy) do
    { 'due_pending' => 3, 'oldest_due_at' => (now - 2.minutes).iso8601, 'failed_send_24h' => 0,
      'stuck' => 0, 'last_activity_at' => (now - 1.minute).iso8601 }
  end

  def alerts_for(health:, whatsapp: 'connected', at: now)
    described_class.new(1, now: at, health_fetcher: -> { health }, whatsapp_fetcher: -> { whatsapp }).call['alerts']
  end

  it 'reports nothing when the queue moves and WhatsApp is connected' do
    expect(alerts_for(health: healthy)).to eq([])
  end

  it 'alerts when WhatsApp is disconnected' do
    expect(alerts_for(health: healthy, whatsapp: 'disconnected').map { |a| a['key'] }).to eq(['whatsapp_disconnected'])
  end

  it 'does not raise a false disconnection when the status is unknown' do
    expect(alerts_for(health: healthy, whatsapp: nil)).to eq([])
  end

  it 'alerts when due follow-ups wait and nothing was processed for 10 minutes' do
    stalled = healthy.merge('oldest_due_at' => (now - 30.minutes).iso8601, 'last_activity_at' => (now - 25.minutes).iso8601)
    alert = alerts_for(health: stalled).sole
    expect(alert).to include('key' => 'queue_stalled', 'count' => 3)
    expect(alert['message']).to include('25 minutos')
  end

  it 'does not call the queue stalled outside the dispatch window or right after it opens' do
    stalled = healthy.merge('oldest_due_at' => (now - 10.hours).iso8601, 'last_activity_at' => (now - 10.hours).iso8601)
    expect(alerts_for(health: stalled, at: Time.zone.parse('2026-12-05T09:00:00Z'))).to eq([]) # 06:00 local
    expect(alerts_for(health: stalled, at: Time.zone.parse('2026-12-05T10:05:00Z'))).to eq([]) # 07:05 local
  end

  it 'alerts on stuck sends and failures of the last 24 hours' do
    keys = alerts_for(health: healthy.merge('stuck' => 2, 'failed_send_24h' => 1)).map { |a| a['key'] }
    expect(keys).to eq(%w[queue_stuck send_failed])
  end

  it 'warns when the queue health cannot be read' do
    expect(alerts_for(health: nil).map { |a| a['key'] }).to eq(['queue_unreachable'])
  end
end
