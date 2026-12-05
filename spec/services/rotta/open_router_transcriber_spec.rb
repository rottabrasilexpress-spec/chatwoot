require 'rails_helper'

RSpec.describe Rotta::OpenRouterTranscriber do
  let(:http_client) { class_double(HTTParty) }
  let(:audio) { StringIO.new('fake-audio') }
  let(:transcriber) { described_class.new(http_client: http_client) }

  def response(code, body)
    instance_double(HTTParty::Response, code: code, success?: code.between?(200, 299), parsed_response: body, body: body.to_json)
  end

  before do
    allow(ENV).to receive(:[]).and_call_original
    allow(ENV).to receive(:[]).with('OPENROUTER_API_KEY').and_return('test-key')
  end

  it 'sends base64 audio to the cheapest model and returns the text' do
    allow(http_client).to receive(:post).and_return(response(200, { 'text' => ' Olá, tudo bem? ' }))

    expect(transcriber.transcribe(file: audio, filename: 'voz.ogg')).to eq('Olá, tudo bem?')
    expect(http_client).to have_received(:post) do |endpoint, options|
      expect(endpoint).to eq(described_class::ENDPOINT)
      body = JSON.parse(options[:body])
      expect(body['model']).to eq('openai/whisper-large-v3-turbo')
      expect(body['language']).to eq('pt')
      expect(body['input_audio']).to eq('data' => Base64.strict_encode64('fake-audio'), 'format' => 'ogg')
    end
  end

  it 'maps the file extension to a supported audio format' do
    allow(http_client).to receive(:post).and_return(response(200, { 'text' => 'ok' }))

    transcriber.transcribe(file: audio, filename: 'voz.opus')

    expect(http_client).to have_received(:post) do |_endpoint, options|
      expect(JSON.parse(options[:body]).dig('input_audio', 'format')).to eq('ogg')
    end
  end

  it 'falls back to the second model when the first one fails' do
    allow(http_client).to receive(:post).and_return(response(502, {}), response(200, { 'text' => 'ok' }))

    expect(transcriber.transcribe(file: audio, filename: 'voz.webm')).to eq('ok')
    expect(http_client).to have_received(:post).twice
  end

  it 'tries the next model when one model is forbidden' do
    allow(http_client).to receive(:post)
      .and_return(response(403, { 'error' => { 'message' => 'model not allowed' } }), response(200, { 'text' => 'ok' }))

    expect(transcriber.transcribe(file: audio, filename: 'voz.ogg')).to eq('ok')
  end

  it 'does not retry when the key is rejected' do
    allow(http_client).to receive(:post).and_return(response(401, { 'error' => 'invalid key' }))

    expect { transcriber.transcribe(file: audio, filename: 'voz.ogg') }
      .to raise_error(described_class::KeyRejectedError)
    expect(http_client).to have_received(:post).once
  end

  it 'is unavailable without the key' do
    allow(ENV).to receive(:[]).with('OPENROUTER_API_KEY').and_return(nil)

    expect(described_class.available?).to be(false)
  end
end
