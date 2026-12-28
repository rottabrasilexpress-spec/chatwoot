require 'rails_helper'

RSpec.describe Rotta::CaioWaiting do
  let(:account) { create(:account) }
  let(:contact) { create(:contact, account: account, name: 'Marina Exemplo', phone_number: '+5511900000000') }
  let(:now) { Time.find_zone(RottaPickup::TIME_ZONE).local(2026, 12, 28, 15, 0) }
  let(:http) { class_double(HTTParty, post: instance_double(HTTParty::Response, success?: true, code: 200)) }
  let!(:conversation) do
    create(:label, account: account, title: 'caio-atencao')
    create(:conversation, account: account, contact: contact).tap do |item|
      item.update_labels(['caio-atencao'])
      item.update!(additional_attributes: { 'rotta_caio_attention' => reason })
    end
  end
  let(:reason) { { 'category' => 'documento', 'reason' => 'Cliente enviou um documento', 'applied_at' => (now - 27.hours).iso8601 } }

  def round(at = now)
    described_class.new(account, http_client: http, now: at).call
  end

  it 'tells Caio once how long the client waits, and again in the morning' do
    2.times { round }
    expect(http).to have_received(:post).once.with(a_string_ending_with('/send/text'), hash_including(body: /Marina Exemplo.*1 dia e 3 h/m))
    round(now + 17.hours)
    expect(http).to have_received(:post).twice
  end

  it 'stays quiet at night, before one hour and for who was answered' do
    round(now + 6.hours)
    conversation.update!(additional_attributes: { 'rotta_caio_attention' => reason.merge('applied_at' => (now - 30.minutes).iso8601) })
    round
    conversation.update!(additional_attributes: { 'rotta_caio_attention' => reason.merge('answered' => { 'how' => 'resposta' }) })
    round
    expect(http).not_to have_received(:post)
  end

  it 'counts from the first reason while nobody answers' do
    expect(Rotta::PersonNeeded.still_waiting({ 'applied_at' => 'antes' }, { 'applied_at' => 'agora' })).to include('waiting_since' => 'antes')
  end
end
