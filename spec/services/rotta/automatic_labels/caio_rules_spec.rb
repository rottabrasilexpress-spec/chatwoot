require 'rails_helper'

RSpec.describe Rotta::AutomaticLabels::CaioRules do
  def analysis(text)
    described_class.analyze(text)
  end

  def categories(text)
    analysis(text).categories
  end

  it 'flags closing intent in any phase' do
    expect(analysis('Quero fechar').categories(described_class::ANY)).to eq(['quer_fechar'])
    expect(analysis('pode fechar').categories(described_class::ANY)).to eq(['quer_fechar'])
  end

  it 'flags closing with an obstacle' do
    expect(categories('quero fechar mas só consigo pagar mês que vem')).to include('quer_fechar_com_empecilho')
  end

  it 'counts bare acceptance words only after a quote' do
    expect(analysis('Aceito').categories(described_class::ANY)).to be_empty
    expect(analysis('Aceito').categories(described_class::POST)).to eq(['quer_fechar'])
  end

  it 'reads closing with another company as a refusal' do
    ['ja fechamos o contrato com uma empresa do RS', 'Já está fechado com a Granero', 'Mas não vou prosseguir com vocês',
     'consegui um frete mais em conta', 'Por enquanto não vamos fecha tá bom', 'Cancelar'].each do |text|
      expect(analysis(text)).to be_idle, text
    end
  end

  it 'reads a plain "não quero" or "não há mais necessidade" and a warm goodbye as idle' do
    ['Não quero', 'não quero, obrigada', 'Bom dia. Não há mais necessidade. Obrigada', 'Não é mais necessário',
     'Obrigada pessoal. Forte abraço.', 'Obrigado por tudo, boa sorte pra vocês',
     'Bom dia, podemos estar encerrando', 'Oii não vou acabar precisando mais, mas muito obrigada',
     'Boom dia! Tudo bem? Vamos vender os móveis ao invés de fazer a mudança. Muito obrigada',
     'Obrigada mesmo pelo carinho. Bom trabalho pra vc',
     'Eu agradeço sua paciência e compreensão, tenha um bom natal e ano novo 🌲', 'Feliz Natal e boas festas! 🙏🏻',
     'Igualmente, feliz ano novo pra vcs'].each do |text|
      expect(analysis(text)).to be_idle, text
    end
  end

  it 'still reads a revision or a question as a request' do
    expect(analysis('Não quero o armário, pode refazer?')).not_to be_idle
    expect(analysis('Obrigada pessoal, qual o valor com montagem?')).not_to be_idle
    expect(analysis('Isso mesmo')).not_to be_idle
    expect(analysis('Tô no trabalho')).not_to be_idle
  end

  it 'leaves a revision of the quote to the assistant, never to a Caio rule' do
    ['Pode refazer o orçamento sem os ajudantes?', 'Refaz o orçamento sem ajudante, pra ficar mais barato',
     'Ainda tenho interesse, pode refazer o orçamento?', 'Coloca pra mim sem ajudante', 'Tira a montagem'].each do |text|
      expect(analysis(text)).to be_revision, text
      expect(analysis(text).categories(described_class::ANY, described_class::POST)).to be_empty, text
    end
  end

  it 'keeps asking for a lower price as a negotiation, even with "refazer"' do
    ['Refaz o orçamento com desconto?', 'Pode refazer o orçamento mais barato?'].each do |text|
      expect(analysis(text)).not_to be_revision, text
      expect(analysis(text).categories(described_class::POST)).to include('negociacao'), text
    end
  end

  it 'keeps a price objection after a refusal' do
    expect(categories('o valor nao deu pra mim ficou alto')).to include('negociacao')
  end

  it 'does not read "fechar o aluguel" as closing the move' do
    expect(categories('preciso fechar o aluguel primeiro')).not_to include('quer_fechar')
  end

  it 'treats greetings, dots and deferrals as idle' do
    expect(analysis('Bom dia tudo bem?').greeting).to be(true)
    expect(categories('Bom dia tudo bem?')).to be_empty
    expect(analysis('.')).to be_idle
    expect(analysis('Daqui 1 ano')).to be_idle
    expect(analysis('Gostei vou olhar direitinho e aviso em breve')).to be_idle
  end

  it 'marks spam and reactions as automatic replies' do
    expect(analysis('Seu numero pode ser desabilitado, faça uma recarga').auto_reply).to be(true)
    expect(analysis('❤️ [ reação ]').auto_reply).to be(true)
    expect(analysis('**Reply:** ❤️ Reagiu a uma mensagem').auto_reply).to be(true)
  end

  it 'ignores lines quoted from the company' do
    expect(categories("> Quero fechar\nok")).to be_empty
  end

  it 'marks a commercial question for checking' do
    expect(analysis('Qual o prazo de entrega?').categories(described_class::CHECK)).to eq(['duvida_comercial'])
  end

  it 'reads a chase for an answer or a price as a complaint' do
    ['Boa tarde Algum retorno?', 'Vc não mim falou o valor', 'Já se passaram 24h',
     'Ainda não recebi o orçamento', 'Como faço pra conseguir o rastreamento da minha mudança'].each do |text|
      expect(analysis(text).categories(described_class::ANY)).to include('reclamacao'), text
    end
  end

  it 'keeps a soft chase for the unanswered check' do
    expect(analysis('valor do orçamento solicitado').chase).to be(true)
    expect(analysis('E o valor?').chase).to be(true)
    expect(analysis('valor do orçamento solicitado').categories(described_class::ANY)).to be_empty
    expect(analysis('Vocês fazem rastreamento?').categories(described_class::ANY)).to be_empty
    expect(analysis('Qual o valor').chase).to be(false)
    expect(analysis('Ok aguardo retorno! Obrigada').chase).to be(false)
    expect(analysis('E valor exato é 3750').chase).to be(false)
  end

  it 'covers other ways of closing, paying, asking for a person and chasing' do
    {
      'tem alguém humano ai?' => 'pediu_atendente', 'liga pra mim por favor' => 'pediu_atendente',
      'negócio fechado' => 'quer_fechar', 'vou querer a opção 1' => 'quer_fechar',
      'como faço o pix do sinal?' => 'pagamento', 'me passa os dados pra transferência' => 'pagamento',
      'ainda estou esperando o valor' => 'reclamacao', 'até agora nada' => 'reclamacao',
      'desisto, vcs não respondem' => 'reclamacao', 'pode emitir a nota?' => 'contrato'
    }.each do |text, category|
      expect(analysis(text).categories(described_class::ANY)).to include(category), text
    end
    %w[fechado! topo].each { |text| expect(analysis(text).categories(described_class::POST)).to eq(['quer_fechar']), text }
    expect(analysis('outra empresa me cobrou 2500').categories(described_class::POST)).to eq(['negociacao'])
    expect(analysis('vou precisar remarcar a data').categories(described_class::POST)).to eq(['remarcacao'])
    expect(analysis('estou no aguardo do orçamento').chase).to be(true)
    expect(analysis('vcs vão me mandar o valor?').chase).to be(true)
  end

  it 'does not read a vehicle invoice or a passing word as a signal' do
    ['Ela é uma moto elétrica só precisa da nota fiscal.', 'Vcs emitem nota fiscal?', 'topo de linha a geladeira',
     'fechado com a granero', 'ainda estou aguardando retorno do RH'].each do |text|
      expect(analysis(text).categories(described_class::ANY, described_class::POST)).to be_empty, text
    end
  end

  it 'does not read waiting on someone else as a complaint' do
    ['Estou aguardando retorno de aprovação', 'Sim tô esperando a resposta do RH'].each do |text|
      expect(analysis(text).categories(described_class::ANY)).to be_empty, text
    end
    expect(analysis('Estou aguardando resposta desde cedo').categories(described_class::ANY)).to eq(['reclamacao'])
  end

  it 'keeps the request of a client who refuses only a part' do
    {
      'Não vou precisar de ajudante, quero fechar' => 'quer_fechar',
      'Cancela a montagem e pode fechar' => 'quer_fechar',
      'Já está fechado, pode mandar o contrato' => 'contrato'
    }.each do |text, category|
      expect(analysis(text)).not_to be_idle, text
      expect(categories(text)).to include(category), text
    end
  end

  it 'does not take a condition, a payment or a closing with us for a refusal' do
    ['Se não baixar eu não vou fechar', 'Se não conseguir por 3 mil vou fechar com outra',
     'Já consegui o dinheiro do sinal, quero pagar', 'Já achei meu CPF, segue abaixo',
     'Meu esposo já fechou com vocês'].each do |text|
      expect(analysis(text)).not_to be_idle, text
    end
    ['Não vou precisar de montagem', 'Já consegui as caixas', 'Não vai dar pra fechar mesmo'].each do |text|
      expect(analysis(text)).to be_idle, text
    end
  end

  it 'knows a damage word alone from a complaint' do
    ['A geladeira está quebrada, essa não vai', 'O armário está riscado, pode levar assim mesmo'].each do |text|
      expect(described_class.only_damage?(analysis(text).text)).to be(true), text
    end
    ['A geladeira quebrou e ninguém me responde', 'Isso é um absurdo', 'Vou levar a geladeira'].each do |text|
      expect(described_class.only_damage?(analysis(text).text)).to be(false), text
    end
  end

  it 'knows who is sending what the contract needs' do
    ask = 'Ainda preciso dos endereços de origem e destino e da foto do documento pra seguir com o contrato.'
    expect(described_class.contract_ask?(ask)).to be(true)
    expect(described_class.contract_ask?('Para calcular o orçamento, me passa o endereço de origem?')).to be(false)

    { 'Endereço de origem: Estrada Fulano, 596, casa 188B' => :dados, 'Rua das Acácias, 25, apto 401' => :dados, '529.982.247-25' => :dados,
      'To na rua agora, assim que chegar em casa mando pra vc' => :promessa, 'Já te mando tudo só um momento' => :promessa,
      'vou passar o número para ele' => nil, 'ok obrigado' => nil }.each do |text, answer|
      expect(described_class.contract_answer(analysis(text).text)).to eq(answer), text
    end
  end

  it 'tells a client from an auto reply' do
    ['No momento estou sem dinheiro, consegue fazer por 2 mil?', 'Qual o horário de atendimento de vocês?',
     'Tem cupom de desconto?'].each { |text| expect(analysis(text).auto_reply).to be(false), text }
    ['No momento não posso falar', 'Nosso horário de atendimento é das 8h às 18h. Em que podemos ajudar?',
     'No momento não posso atender. Deixe sua mensagem', 'Mensagem automática'].each do |text|
      expect(analysis(text).auto_reply).to be(true), text
    end
  end
end
