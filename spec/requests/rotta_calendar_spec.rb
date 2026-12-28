require 'rails_helper'

RSpec.describe 'Rotta calendar' do
  let(:account) { create(:account) }
  let(:agent) { create(:user, account: account, role: :administrator, name: 'Kelvin') }
  let(:profile) { { 'origin' => 'Contagem - MG', 'destination' => 'Irecê - BA', 'helpers_origin' => '2', 'helpers_destination' => '0' } }
  let(:contact) { create(:contact, account: account, name: 'Marina', custom_attributes: { 'rotta_move_profile' => profile }) }
  let(:conversation) { create(:conversation, account: account, contact: contact) }
  let(:headers) { agent.create_new_auth_token }
  let(:base) { "/api/v1/accounts/#{account.id}/rotta_calendar" }
  let(:move_url) { "#{base}/moves/#{conversation.display_id}" }
  let(:today) { RottaPickup.today }

  before do
    allow(Rotta::Calendar::Store).to receive(:new).and_return(FakeCalendarStore.new)
    create(:label, account: account, title: 'clientes-fechados')
    conversation.update_labels(['clientes-fechados'])
    RottaPickup.save_for!(conversation, starts_on: (today + 3).iso8601, ends_on: nil, delivery_on: (today + 6).iso8601)
  end

  def call(verb, url, params = {})
    public_send(verb, url, params: params, headers: headers, as: (verb == :get ? nil : :json))
    response.parsed_body
  end

  it 'shows closed clients with places, helpers and dates' do
    move = call(:get, base)['moves'].sole
    expect(move).to include('id' => conversation.display_id, 'name' => 'Marina', 'origin' => 'Contagem - MG', 'delivery_source' => 'chat')
    expect(move['helpers']).to eq('origin' => { 'count' => 2, 'status' => 'pending' }, 'destination' => { 'count' => 0, 'status' => 'none' })
  end

  it 'lets a move go two months after the delivery, and four without a delivery day' do
    pickup = conversation.reload.rotta_pickup
    shown = -> { call(:get, base, from: (today - 200).iso8601, to: today.iso8601)['moves'].size }
    pickup.update!(starts_on: today - 90, delivery_on: today - 2.months)
    expect(shown.call).to eq(1)
    pickup.update!(delivery_on: today - 2.months - 1)
    expect(shown.call).to eq(0)
    pickup.update!(delivery_on: nil)
    expect(shown.call).to eq(1)
    pickup.update!(starts_on: today - 4.months - 1)
    expect(shown.call).to eq(0)
  end

  it 'asks for the helpers until somebody confirms them' do
    expect(call(:get, "#{base}/alerts")).to include('waiting' => 1)
    move = call(:patch, "#{move_url}/crew", place: 'origin', hired: true)['move']
    expect(move.dig('helpers', 'origin')).to include('status' => 'hired', 'by' => 'Kelvin')
    expect(call(:get, "#{base}/alerts")).to include('waiting' => 0, 'rows' => [])
    # One more helper in the profile opens the question again.
    contact.reload.update!(custom_attributes: contact.custom_attributes.deep_merge('rotta_move_profile' => { 'helpers_origin' => '3' }))
    expect(call(:get, "#{base}/alerts")).to include('waiting' => 1)
  end

  it 'asks once for each client, and keeps the whole client quiet until the morning' do
    contact.update!(custom_attributes: { 'rotta_move_profile' => profile.merge('disassembly_items' => 'Guarda-roupa') })
    rows = call(:get, "#{base}/alerts")['rows']
    expect(rows.pluck('role')).to include('helper', 'fitter')
    call(:post, "#{base}/alerts/later", items: [rows.first.slice('id', 'days')])
    alerts = call(:get, "#{base}/alerts")
    expect(alerts['rows']).to be_empty
    expect(alerts['waiting']).to be_positive
  end

  it 'asks again in the next morning, or after lunch on the day of the move' do
    morning = Time.find_zone(RottaPickup::TIME_ZONE).local(2026, 12, 28, 9, 30)
    alerts = Rotta::Calendar::HelperAlerts
    expect(alerts.asks_again_at(today: false, now: morning)).to eq(morning.change(day: 29, hour: 8))
    expect(alerts.asks_again_at(today: true, now: morning)).to eq(morning.change(hour: 14))
    expect(alerts.asks_again_at(today: true, now: morning.change(hour: 15))).to eq(morning.change(day: 29, hour: 8))
  end

  it 'asks for who takes the furniture apart too, by the name of each piece' do
    services = { 'disassembly_items' => 'Guarda-roupa; Cama box', 'assembly_items' => 'NÃO (por conta do cliente)' }
    contact.update!(custom_attributes: { 'rotta_move_profile' => profile.merge(services) })
    move = call(:get, base)['moves'].sole
    expect(move['fitters']['origin']).to eq('items' => ['Guarda-roupa', 'Cama box'], 'status' => 'pending')
    expect(move['fitters']['destination']).to eq('items' => [], 'status' => 'none')
    expect(call(:get, "#{base}/alerts")['rows'].pluck('role')).to contain_exactly('helper', 'fitter')

    move = call(:patch, "#{move_url}/crew", place: 'origin', role: 'fitter', hired: true)['move']
    expect(move.dig('fitters', 'origin')).to include('status' => 'hired', 'by' => 'Kelvin')
    expect(move.dig('helpers', 'origin', 'status')).to eq('pending')
    call(:patch, "#{move_url}/crew", place: 'destination', role: 'fitter', hired: true)
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'marks what already happened, on the day it did, and takes it back' do
    call(:patch, "#{move_url}/done", kind: 'delivery', done: true)
    expect(response).to have_http_status(:unprocessable_entity)

    move = call(:patch, "#{move_url}/done", kind: 'pickup', done: true)['move']
    expect(move).to include('starts_on' => today.iso8601, 'done' => { 'pickup' => true, 'delivery' => false })
    move = call(:patch, "#{move_url}/done", kind: 'pickup', done: false)['move']
    expect(move['done']).to eq('pickup' => false, 'delivery' => false)
  end

  it 'knows a finished client is over once the delivery day has passed' do
    create(:label, account: account, title: 'finalizados')
    conversation.update_labels(['finalizados'])
    pickup = conversation.reload.rotta_pickup
    pickup.update!(starts_on: today - 4, delivery_on: today + 1)
    expect(call(:get, base)['moves'].sole['done']).to eq('pickup' => true, 'delivery' => false)
    pickup.update!(delivery_on: today - 1)
    expect(call(:get, base)['moves'].sole['done_by']).to eq('pickup' => 'delivered', 'delivery' => 'label')
  end

  it 'saves dates, refuses a screen that was behind and takes a change back' do
    shown = { starts_on: (today + 3).iso8601, ends_on: '', delivery_on: (today + 6).iso8601 }
    move = call(:patch, "#{move_url}/dates", starts_on: (today + 4).iso8601, ends_on: '', delivery_on: (today + 7).iso8601, expected: shown)['move']
    expect(move['log'].pluck('kind')).to contain_exactly('pickup', 'delivery')
    call(:patch, "#{move_url}/dates", starts_on: (today + 5).iso8601, ends_on: '', delivery_on: (today + 7).iso8601, expected: shown)
    expect(response).to have_http_status(:conflict)
    move = call(:post, "#{move_url}/undo", entry_ids: move['log'].pluck('id'))['move']
    expect(move).to include('starts_on' => (today + 3).iso8601, 'delivery_on' => (today + 6).iso8601)
  end

  it 'accepts the day the client asked for' do
    request = { 'kind' => 'pickup', 'date' => (today + 2).iso8601, 'message_id' => 7, 'reason' => 'pedido', 'quote' => 'pode ser antes?' }
    RottaMovePlan.for(conversation).change! { { watch: { 'requests' => { 'pickup' => request } } } }
    move = call(:post, "#{move_url}/request", kind: 'pickup', message_id: 7, accept: true)['move']
    expect(move).to include('starts_on' => (today + 2).iso8601, 'requests' => [])
    call(:post, "#{move_url}/request", kind: 'pickup', message_id: 7, accept: true)
    expect(response).to have_http_status(:conflict)
  end

  it 'reads the conversation in the background and comes back for the answer' do
    watch = instance_double(Rotta::Calendar::DateWatch, call: { status: 'lido', decisions: [{ kind: 'pickup' }] })
    allow(Rotta::Calendar::DateWatch).to receive(:new).and_return(watch)

    call(:post, "#{move_url}/read")
    expect(response).to have_http_status(:accepted)
    expect(call(:get, "#{move_url}/read")).to eq('reading' => true)
    Rotta::MoveReadJob.perform_now(conversation.id, 10, false)
    expect(call(:get, "#{move_url}/read")).to include('found' => 1, 'move' => include('id' => conversation.display_id))
  end

  describe 'finishing a move' do
    let(:signers) { [{ 'role' => 'customer', 'status' => 'pending', 'phone' => '11982370000' }, { 'role' => 'driver', 'status' => 'signed' }] }
    let(:inventory) do
      { 'state' => 'partial', 'envelope_id' => 'e1', 'can_remind' => true, 'signers' => signers,
        'sent_at' => 2.days.ago.iso8601, 'deadline_at' => 1.day.from_now.iso8601 }
    end

    def freight(paid:)
      stages = %w[sinal coleta entrega].each_with_index.map { |key, index| { 'key' => key, 'amount' => 1000.0, 'paid' => index < paid } }
      { 'id' => 'f1', 'status' => 'active', 'collection_date' => (today - 1).iso8601, 'delivery_date' => today.iso8601,
        'docs' => { 'contract' => { 'state' => 'signed' }, 'inventory' => inventory }, 'payments' => { 'total' => 3000.0, 'stages' => stages } }
    end

    def hub!(paid:)
      contact.reload.update!(custom_attributes: contact.custom_attributes.merge('rotta_hub' => { 'linked' => true, 'freights' => [freight(paid: paid)] }))
    end

    before do
      create(:label, account: account, title: 'finalizados')
      RottaPickup.save_for!(conversation, starts_on: (today - 1).iso8601, ends_on: nil, delivery_on: today.iso8601)
    end

    it 'asks only when it was delivered and paid, and changes only that label' do
      hub!(paid: 2)
      call(:patch, "#{move_url}/done", kind: 'delivery', done: true)
      expect(call(:get, "#{base}/alerts")['finish']).to be_empty
      call(:patch, "#{move_url}/finish", finished: true)
      expect(response).to have_http_status(:conflict)

      hub!(paid: 3)
      row = call(:get, "#{base}/alerts")['finish'].sole
      expect(row).to include('id' => conversation.display_id, 'finish' => a_hash_including('ready' => true, 'delivered' => true, 'total' => 3000.0))
      conversation.reload.update_labels(%w[clientes-fechados caio-atencao])
      call(:patch, "#{move_url}/finish", finished: true)
      expect(conversation.reload.label_list).to contain_exactly('finalizados', 'caio-atencao')

      call(:patch, "#{move_url}/finish", finished: false)
      expect(conversation.reload.label_list).to contain_exactly('clientes-fechados', 'caio-atencao')
      expect(call(:get, "#{base}/alerts")['finish']).to be_empty
    end

    it 'does not go after the signature of a finished client' do
      hub!(paid: 3)
      call(:patch, "#{move_url}/done", kind: 'delivery', done: true)
      expect(call(:get, "#{base}/alerts")['signatures'].size).to eq(1)
      call(:patch, "#{move_url}/finish", finished: true)
      expect(call(:get, "#{base}/alerts")['signatures']).to be_empty
    end

    it 'tells the client did not sign, and keeps quiet for who asks' do
      hub!(paid: 1)
      row = call(:get, "#{base}/alerts")['signatures'].sole
      expect(row).to include('doc' => 'inventory', 'driver_signed' => true, 'freight_id' => 'f1')
      call(:post, "#{base}/alerts/later", notices: [{ id: conversation.display_id, kind: 'inventory', level: row['level'] }])
      expect(call(:get, "#{base}/alerts")['signatures']).to be_empty
    end

    it 'stops asking for one document for the whole team, until it is sent again' do
      hub!(paid: 1)
      row = call(:get, "#{base}/alerts")['signatures'].sole
      stop = { doc: row['doc'], envelope_id: row['envelope_id'] }
      call(:patch, "#{move_url}/signature", **stop, stopped: true)
      expect(call(:get, "#{base}/alerts")['signatures']).to be_empty

      signatures = Rotta::Calendar::Signatures
      attributes = conversation.reload.additional_attributes
      expect(signatures.stopped?(attributes, doc: row['doc'], envelope_id: row['envelope_id'])).to be(true)
      expect(signatures.stopped?(attributes, doc: row['doc'], envelope_id: 'another')).to be(false)

      call(:patch, "#{move_url}/signature", **stop, stopped: false)
      expect(call(:get, "#{base}/alerts")['signatures'].size).to eq(1)
    end
  end
end
