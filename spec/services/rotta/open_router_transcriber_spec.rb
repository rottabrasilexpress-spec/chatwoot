require 'rails_helper'

RSpec.describe Rotta::OpenRouterTranscriber do
  let(:http_client) { class_double(HTTParty) }
  let(:audio) { StringIO.new('fake-audio') }
  let(:transcriber) { described_class.new(http_client: http_client) }

  def response(code, body)
    instance_double(HTTParty::Response, code: code, success?: code.between?(200, 299), parsed_response: body)
  end

  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with('OPENROUTER_API_KEY').and_return('test-key')
  end

  it 'sends the audio to the cheapest model and returns the text' do
    allow(http_client).to receive(:post).and_return(response(200, { 'text' => ' Olá, tudo bem? ' }))

    expect(transcriber.transcribe(file: audio, filename: 'voz.ogg')).to eq('Olá, tudo bem?')
    expect(http_client).to have_received(:post).with(
      described_class::ENDPOINT,
      hash_including(multipart: true, body: hash_including(model: 'openai/whisper-large-v3-turbo', language: 'pt'))
    )
  end

  it 'falls back to the second model when the first one fails' do
    allow(http_client).to receive(:post).and_return(response(502, {}), response(200, { 'text' => 'ok' }))

    expect(transcriber.transcribe(file: audio, filename: 'voz.webm')).to eq('ok')
    expect(http_client).to have_received(:post).twice
  end

  it 'does not retry when the key is rejected' do
    allow(http_client).to receive(:post).and_return(response(401, {}))

    expect { transcriber.transcribe(file: audio, filename: 'voz.ogg') }
      .to raise_error(described_class::KeyRejectedError)
    expect(http_client).to have_received(:post).once
  end

  it 'is unavailable without the key' do
    allow(ENV).to receive(:[]).with('OPENROUTER_API_KEY').and_return(nil)

    expect(described_class.available?).to be(false)
  end
end
