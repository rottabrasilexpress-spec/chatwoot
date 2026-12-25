require 'rails_helper'

RSpec.describe Rotta::AutomaticLabels::HumanNeedClassifier do
  def response_with(content)
    double(success?: true, code: 200, parsed_response: { 'choices' => [{ 'message' => { 'content' => content } }] })
  end

  it 'sends the model with fallbacks, JSON mode and a bounded context' do
    http_client = double
    request = nil
    allow(http_client).to receive(:post) do |*arguments|
      request = arguments
      response_with('{"needs_human":true,"confidence":0.91,"category":"duvida_comercial","reason":"pergunta sobre o valor"}')
    end

    decision = described_class.new(http_client:, api_key: 'test-key').call(
      last_message: 'x' * 3000, phase: 'post_quote', hint: 'duvida_comercial',
      recent_messages: Array.new(20) { |index| { role: 'cliente', content: "mensagem #{index} #{'y' * 900}" } }
    )

    body = JSON.parse(request[1][:body])
    expect(request[0]).to eq(described_class::ENDPOINT)
    expect(body['models']).to eq([described_class::MODEL, *described_class::FALLBACK_MODELS])
    expect(body['max_tokens']).to eq(described_class::MAX_TOKENS)
    expect(body['response_format']).to eq('type' => 'json_object')
    context = JSON.parse(body['messages'][1]['content'])
    expect(context['mensagens_recentes'].size).to eq(described_class::MAX_CONTEXT_MESSAGES)
    expect(decision).to have_attributes(needs_human: true, confidence: 0.91, category: 'duvida_comercial')
  end

  it 'maps an unknown category to ia' do
    http_client = double(post: response_with('{"needs_human":true,"confidence":0.8,"category":"outra","reason":"x"}'))

    decision = described_class.new(http_client:, api_key: 'test-key').call(last_message: 'valor')

    expect(decision.category).to eq('ia')
  end

  it 'fails closed when the model does not return valid JSON' do
    http_client = double(post: response_with('não sei'))

    expect do
      described_class.new(http_client:, api_key: 'test-key').call(last_message: 'valor')
    end.to raise_error(described_class::Error)
  end

  it 'fails without an API key' do
    expect do
      described_class.new(http_client: double, api_key: '').call(last_message: 'valor')
    end.to raise_error(described_class::Error)
  end

  it 'decides whether a closed client is giving up' do
    http_client = double
    request = nil
    allow(http_client).to receive(:post) do |*arguments|
      request = arguments
      response_with('{"alert":true,"confidence":0.95,"reason":"desistiu da mudança"}')
    end

    decision = described_class.new(http_client:, api_key: 'test-key')
                              .closed_exit_decision(last_message: 'Desisti da mudança', phase: 'closed')

    system_message = JSON.parse(request[1][:body])['messages'][0]['content']
    expect(system_message).to eq(described_class::CLOSED_EXIT_PROMPT)
    expect(decision).to have_attributes(alert?: true, confidence: 0.95, reason: 'desistiu da mudança')
  end

  it 'decides whether somebody has to see what a closed client wrote' do
    http_client = double
    request = nil
    allow(http_client).to receive(:post) do |*arguments|
      request = arguments
      response_with('{"alert":true,"confidence":0.97,"reason":"falta uma caixa da mudança"}')
    end

    decision = described_class.new(http_client:, api_key: 'test-key')
                              .closed_unanswered_decision(last_message: 'Está faltando uma caixa', phase: 'closed')

    system_message = JSON.parse(request[1][:body])['messages'][0]['content']
    expect(system_message).to eq(described_class::CLOSED_UNANSWERED_PROMPT)
    expect(decision).to have_attributes(alert?: true, confidence: 0.97, reason: 'falta uma caixa da mudança')
  end

  it 'decides whether an archived client goes back to the assistant' do
    http_client = double
    request = nil
    allow(http_client).to receive(:post) do |*arguments|
      request = arguments
      response_with('{"resume":true,"confidence":0.88,"reason":"cliente voltou a pedir o orçamento"}')
    end

    decision = described_class.new(http_client:, api_key: 'test-key')
                              .resume_decision(last_message: 'Bom dia', recent_messages: [{ role: 'empresa', content: 'Qual o destino?' }])

    body = JSON.parse(request[1][:body])
    expect(body['messages'][0]['content']).to eq(described_class::RESUME_PROMPT)
    expect(JSON.parse(body['messages'][1]['content'])).to include('ultima_mensagem_do_cliente' => 'Bom dia', 'fase' => 'archived')
    expect(decision).to have_attributes(resume: true, confidence: 0.88)
    expect(decision).to be_resume
  end

  it 'uses the quote prompt for a client who already got the quote' do
    request = nil
    http_client = double
    allow(http_client).to receive(:post) do |*arguments|
      request = arguments
      response_with('{"resume":true,"confidence":0.9,"reason":"só cumprimentou"}')
    end

    described_class.new(http_client:, api_key: 'test-key').resume_decision({ last_message: 'Bom dia' }, trail: 'orcamento')

    expect(JSON.parse(request[1][:body])['messages'][0]['content']).to eq(described_class::RESUME_QUOTE_PROMPT)
  end

  it 'refuses a resume decision without a valid confidence' do
    http_client = double(post: response_with('{"resume":true,"confidence":"alta"}'))

    expect do
      described_class.new(http_client:, api_key: 'test-key').resume_decision(last_message: 'Oi')
    end.to raise_error(described_class::Error)
  end

  it 'classifies an image as a document' do
    http_client = double(post: response_with('{"kind":"documento","confidence":0.93,"reason":"foto de RG"}'))

    verdict = described_class.new(http_client:, api_key: 'test-key')
                             .classify_image(bytes: 'abc', content_type: 'image/jpeg', caption: nil)

    expect(verdict).to have_attributes(kind: 'documento', confidence: 0.93)
    expect(verdict).to be_document
  end
end
