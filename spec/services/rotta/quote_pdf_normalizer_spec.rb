require 'rails_helper'

RSpec.describe Rotta::QuotePdfNormalizer do
  def response_with(content)
    double(success?: true, code: 200, parsed_response: { 'choices' => [{ 'message' => { 'content' => content } }] })
  end

  let(:source) { 'mudança da Ana, de Uberaba pra Anápolis, 4.061,23 com 4 ajudantes ou 3211.23 só transporte' }

  it 'returns the rewritten quote and sends the pasted text in JSON mode' do
    rewritten = "👤 CLIENTE: Ana\n📍 ORIGEM: Uberaba/MG\n📍 DESTINO: Anápolis/GO\nValor: ✅ R$ 4.061,23\nValor: ✅ R$ 3.211,23"
    http_client = double
    request = nil
    allow(http_client).to receive(:post) do |*arguments|
      request = arguments
      response_with({ text: rewritten }.to_json)
    end

    text = described_class.new(http_client:, api_key: 'test-key').call(source)

    body = JSON.parse(request[1][:body])
    expect(text).to eq(rewritten)
    expect(body['models']).to eq(described_class::MODELS)
    expect(body['response_format']).to eq('type' => 'json_object')
    expect(body['messages'][1]['content']).to eq(source)
  end

  it 'refuses an answer with a value that is not in the pasted text' do
    http_client = double(post: response_with({ text: "Valor: R$ 4.061,23\nValor: R$ 3.500,00" }.to_json))

    expect { described_class.new(http_client:, api_key: 'test-key').call(source) }
      .to raise_error(described_class::InventedValueError, /3500/)
  end

  it 'reads values written as "6 mil" and "6.300 reais"' do
    amounts = described_class.amounts('fica 6 mil com ajudantes ou 6.300 reais com montagem, R$ 180,50 de caixas')

    expect(amounts).to include(600_000, 630_000, 18_050)
  end

  it 'fails when the model does not return JSON' do
    http_client = double(post: response_with('não consegui'))

    expect { described_class.new(http_client:, api_key: 'test-key').call(source) }
      .to raise_error(described_class::Error, /JSON/)
  end

  it 'needs the OpenRouter key' do
    expect { described_class.new(http_client: double, api_key: '').call(source) }
      .to raise_error(described_class::Error, /OPENROUTER_API_KEY/)
  end
end
