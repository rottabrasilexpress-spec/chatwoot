require 'rails_helper'

RSpec.describe RottaHub::Sync do
  let(:account) { create(:account) }
  let(:client) { instance_double(RottaHub::Client) }
  let(:sync) { described_class.new(account, client: client) }
  let(:freight) { { 'id' => 'f1', 'code' => 'F-1', 'docs' => {} } }

  before { allow(RottaHub::Client).to receive(:base_url).and_return('https://hub.example') }

  def linked_contact(number)
    trail = { 'v' => 1, 'linked' => true, 'generated_at' => 1.hour.ago.iso8601, 'freights' => [{ 'id' => 'f1' }] }
    create(:contact, account: account, phone_number: "+55119#{number}", custom_attributes: { 'rotta_hub' => trail })
  end

  def answer(phones)
    { 'generated_at' => Time.current.iso8601, 'phones' => phones }
  end

  def linked?(contact)
    contact.reload.custom_attributes.dig('rotta_hub', 'linked')
  end

  it 'keeps every client when the hub answers ok with an empty list' do
    contact = linked_contact('90000001')
    allow(client).to receive(:all_trails).and_return(answer({}))
    sync.sync_all!
    expect(linked?(contact)).to be(true)
  end

  it 'keeps the clients when a large share of them disappears at once' do
    contacts = (1..8).map { |n| linked_contact("9000000#{n}") }
    allow(client).to receive(:all_trails).and_return(answer('1190000001' => [freight]))
    sync.sync_all!
    expect(contacts.map { |contact| linked?(contact) }).to all(be(true))
  end

  it 'still shows a removed client as not registered' do
    kept = linked_contact('90000001')
    removed = linked_contact('90000002')
    allow(client).to receive(:all_trails).and_return(answer('1190000001' => [freight]))
    sync.sync_all!
    expect([linked?(kept), linked?(removed)]).to eq([true, false])
  end

  it 'keeps the trail when a notice answer misses the number asked' do
    contact = linked_contact('90000001')
    allow(client).to receive(:trails).and_return(answer({}))
    sync.sync_keys!(['1190000001'])
    expect(linked?(contact)).to be(true)
  end

  it 'accepts the explicit empty answer of one client' do
    contact = linked_contact('90000001')
    allow(client).to receive(:trails).and_return(answer('1190000001' => []))
    sync.sync_keys!(['1190000001'])
    expect(linked?(contact)).to be(false)
  end
end
