require 'rails_helper'

RSpec.describe RottaAiStatus::ResumeClient do
  let(:connection) { instance_double(Faraday::Connection) }
  let(:url) { 'https://saas.via-cargo.com/webhook/rotta/ai-archive-resume-v1' }
  let(:secret) { 'a' * 48 }
  let(:jid) { '5511991234567@s.whatsapp.net' }

  it 'signs the conversation, the chat and the text' do
    timestamp = Time.current.to_i.to_s
    text = "Bom dia\nAinda preciso da mudança"
    canonical = [timestamp, 'rotta-archive-resume', '42', jid, text].join("\n")
    signature = OpenSSL::HMAC.hexdigest('SHA256', secret, canonical)
    body = JSON.generate(instance: 'rotta', conversation_id: '42', remote_jid: jid, text: text)
    response = instance_double(Faraday::Response, status: 200, success?: true, body: { ok: true, status: 'resumed' }.to_json)

    expect(connection).to receive(:post)
      .with(url, body, hash_including('X-Rotta-Status-Timestamp' => timestamp, 'X-Rotta-Status-Signature' => "sha256=#{signature}"))
      .and_return(response)

    answer = described_class.new(url: url, secret: secret, connection: connection).resume(conversation_id: 42, remote_jid: jid, text: text)

    expect(answer).to include('ok' => true, 'status' => 'resumed')
  end

  it 'raises when n8n did not resume, so the job retries' do
    response = instance_double(Faraday::Response, status: 200, success?: true, body: { ok: false, error: 'invalid' }.to_json)
    allow(connection).to receive(:post).and_return(response)

    expect do
      described_class.new(url: url, secret: secret, connection: connection).resume(conversation_id: 1, remote_jid: jid, text: 'Oi')
    end.to raise_error(described_class::Error)
  end

  it 'does not call anything without a signed endpoint' do
    expect(connection).not_to receive(:post)

    expect do
      described_class.new(url: url, secret: 'curto', connection: connection).resume(conversation_id: 1, remote_jid: jid, text: 'Oi')
    end.to raise_error(described_class::Error)
  end

  it 'derives its address from the status lookup' do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with('ROTTA_AI_RESUME_WEBHOOK_URL').and_return(nil)
    allow(ENV).to receive(:[]).with('ROTTA_AI_STATUS_WEBHOOK_URL').and_return('https://n8n.example/webhook/rotta/ai-status-read-v1')

    expect(described_class.default_url).to eq('https://n8n.example/webhook/rotta/ai-archive-resume-v1')
  end
end
