require 'rails_helper'

# Built from refusals clients actually wrote (December 2026).
RSpec.describe Rotta::AutomaticLabels::RejectionRules do
  def kind(text)
    described_class.call(text).kind
  end

  it 'reads the refusals clients write' do
    {
      'Já fechei com outra empresa, obrigado' => 'fechou_com_outra',
      'Boa tarde, já fechamos o frete' => 'fechou_com_outra',
      'Já contratei outra transportadora' => 'fechou_com_outra',
      'Bom dia, já resolvi, obrigada' => 'fechou_com_outra',
      'Não preciso mais, obrigado' => 'nao_precisa_mais',
      'Não vou precisar mais do serviço' => 'nao_precisa_mais',
      'Desisti da mudança' => 'desistiu',
      'A mudança foi cancelada' => 'nao_precisa_mais',
      'Não tenho interesse' => 'sem_interesse',
      'No momento não vamos seguir com a proposta' => 'sem_interesse',
      'Pode desconsiderar o orçamento' => 'sem_interesse',
      'Não quero' => 'sem_interesse',
      'Para de me mandar mensagem' => 'pediu_para_parar',
      'Muito caro, não tenho interesse' => 'preco',
      'Oii não vou acabar precisando mais, mas muito obrigada' => 'nao_precisa_mais',
      'Bom dia, podemos estar encerrando' => 'sem_interesse',
      'Podemos encerrar' => 'sem_interesse',
      'Boom dia! Tudo bem? Vamos vender os móveis ao invés de fazer a mudança. Muito obrigada' => 'nao_precisa_mais'
    }.each do |text, expected|
      expect(kind(text)).to eq(expected), text
    end
  end

  it 'keeps what is not a final refusal' do
    [
      'Não vou precisar de ajudante',
      'Desisti de levar o rack',
      'Não vamos desistir não',
      'Ainda não fechei com ninguém',
      'Se vocês não responderem hoje vou fechar com outra',
      'Achei caro',
      'Achei um pouco alto o valor',
      'Já fechei com outra empresa?',
      'Vou pensar e te aviso',
      'Não consegui outro frete ainda',
      'Talvez eu não precise mais',
      'Quero fazer um orçamento primeiro',
      'Bom dia. Desisti da mudança! Aguardaremos mais um pouco',
      'Não vamos mais fazer agora, mais pra frente eu chamo',
      '',
      'a' * 400
    ].each do |text|
      expect(described_class.call(text)).not_to be_candidate, text
    end
  end

  # Paula (December 2026): after the discount she refused in pieces and nothing was archived.
  it 'sends a refusal of the value to the AI' do
    {
      'Obrigada. Mas por esse valor não dá' => 'preco',
      'Esse valor de 2,100 não' => 'preco',
      'Infelizmente não faremos o frete' => 'preco',
      'Mesmo assim obrigada pela atenção' => 'preco',
      'Por esse valor não conseguimos' => 'preco',
      'Fica pra próxima, obrigado' => 'preco',
      'Com esse preço não dá pra fechar' => 'preco'
    }.each do |text, expected|
      expect(kind(text)).to eq(expected), text
    end
  end

  it 'keeps a counteroffer and talk about the value' do
    [
      'Se ficar 1500 até poderemos fechar',
      '1500 consegue?',
      'Por isso o valor saiu puxado',
      'Pagamento será a vista',
      'Não dá pra fazer a montagem',
      'Esse valor é com ajudante?'
    ].each do |text|
      expect(described_class.call(text)).not_to be_candidate, text
    end
  end

  it 'knows a company message that answered the negotiation' do
    expect(described_class.final_offer?("Conversei com a equipe e conseguimos melhorar o seu valor 🎉\nDesconto aplicado")).to be(true)
    expect(described_class.final_offer?('Esse é o melhor valor que conseguimos oferecer')).to be(true)
    expect(described_class.final_offer?("ORÇAMENTO FINAL - ROTTA\nValor: R$ 3.000,00")).to be(false)
  end

  it 'takes a kept value for the answer to the negotiation, not for a recalculation' do
    ['Dessa vez não deu para baixar. O diesel em alta pesa bastante.', 'Manteremos o mesmo valor',
     "Entendi sua proposta.\n*Seu orçamento atualizado*\nValor mantido\nTransporte R$ 2.830,00",
     'O máximo que consigo é R$ 2.900,00'].each { |text| expect(described_class.final_offer?(text)).to be(true), text }
    ['Atualizei a lista com as mudanças e consegui manter o mesmo valor',
     "*Seu orçamento atualizado*\nO que mudou: [02] colchão\nValor mantido, a carga segue no mesmo espaço do caminhão",
     'Obrigado, estamos à disposição'].each { |text| expect(described_class.final_offer?(text)).to be(false), text }
  end

  it 'does not take the "valor final" still to be calculated for an answer to the negotiation' do
    ['Vou passar pro setor responsável calcular o valor final e te retorno assim que tiver.',
     'Isso é só uma estimativa, o valor final depende da análise da seguradora.',
     'O orçamento que você recebeu é o valor final. Qual valor você tinha em mente?'].each do |text|
      expect(described_class.final_offer?(text)).to be(false), text
    end
    expect(described_class.final_offer?('Entendemos seu pedido, mas não podemos aplicar desconto nesse orçamento.')).to be(true)
  end

  it 'reads who decided to stay' do
    ['Resolvemos ficar por aqui mesmo, agradeço', 'Vamos ficar na casa onde estamos, obrigada', 'Decidimos não mudar mais']
      .each { |text| expect(kind(text)).to eq('desistiu'), text }
    ['Vou ficar aqui em casa esperando', 'Resolvi ficar com o seguro', 'Decidimos não mudar a data', 'Já resolvemos ficar com a opção 2']
      .each { |text| expect(kind(text)).to be_nil, text }
  end

  it 'reads a polite goodbye of who already hired somebody' do
    {
      'Já fechei com outra transportadora, mas futuramente chamo vocês' => 'fechou_com_outra',
      'Já fechei com outra empresa, quem sabe na próxima' => 'fechou_com_outra',
      'Minha mãe já fechou com o serviço. Muito obrigada' => 'fechou_com_outra',
      'Agradeço, no momento não vou fazer' => 'sem_interesse'
    }.each { |text, expected| expect(kind(text)).to eq(expected), text }
    ['Meu esposo já fechou com vocês', 'Ainda não fechei com outra, quem sabe', 'Não vou fazer a desmontagem',
     'Minha mãe resolveu ir dia 10'].each { |text| expect(kind(text)).to be_nil, text }
  end

  it 'says why a message was kept' do
    expect(described_class.call('Ainda não fechei com ninguém').pattern).to eq('negacao')
    expect(described_class.call('Já fechei?').pattern).to eq('pergunta')
  end
end
