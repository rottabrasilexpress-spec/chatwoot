require 'rails_helper'

# The cases below were also run through the n8n node "Detectar bloco
# PRÉ-ORÇAMENTO" (workflow "ROTTA — KELVIN automático") with the same results.
RSpec.describe Rotta::AutomaticLabels::PreBudgetDetector do
  def pre_budget?(text)
    described_class.match?(text)
  end

  it 'accepts the full pre-quote block' do
    expect(pre_budget?(<<~TEXT)).to be(true)
      PRÉ-ORÇAMENTO
      ORIGEM: São Paulo
      DESTINO: Curitiba
      INVENTÁRIO: cama e geladeira
      EQUIPE: 4 AJUDANTES para CARGA e DESCARGA
      SERVIÇOS: MONTAGEM
      PAGAMENTO: 60% na coleta e 40% na entrega
    TEXT
  end

  it 'accepts a pre-quote without team, services or payment, like n8n' do
    expect(pre_budget?(<<~TEXT)).to be(true)
      *Pré-orçamento*
      *Origem:* Rua A, 10 - Campinas
      *Destino:* Rua B, 20 - Santos
      *Itens:* sofá, guarda-roupa, 10 caixas
    TEXT
  end

  it 'accepts accents, bold markers and other dashes in the heading' do
    expect(pre_budget?("PRE–ORÇAMENTO\nOrigem da mudança - Recife\nDestino da mudança – Natal\nLista de itens: mesa")).to be(true)
    expect(pre_budget?("Preorçamento\nOrigem: A\nDestino: B\nInventário: fogão\nEquipe: 2")).to be(true)
  end

  it 'refuses a heading whose fields are empty' do
    expect(pre_budget?("PRÉ-ORÇAMENTO\nOrigem:\nDestino:\nInventário:\nEquipe: 2")).to be(false)
    expect(pre_budget?("PRÉ-ORÇAMENTO\nOrigem: São Paulo\nDestino: Curitiba\nInventário: ")).to be(false)
  end

  it 'refuses a block that misses Origem, Destino or Inventário' do
    expect(pre_budget?("PRÉ-ORÇAMENTO\nDestino: Curitiba\nInventário: cama")).to be(false)
    expect(pre_budget?("PRÉ-ORÇAMENTO\nOrigem: São Paulo\nInventário: cama")).to be(false)
    expect(pre_budget?("PRÉ-ORÇAMENTO\nOrigem: São Paulo\nDestino: Curitiba")).to be(false)
  end

  it 'refuses the fields without the heading' do
    expect(pre_budget?("Origem: São Paulo\nDestino: Curitiba\nInventário: cama")).to be(false)
    expect(pre_budget?('Vou montar seu orçamento. Qual a origem e o destino?')).to be(false)
  end

  it 'reads each heading as its own block' do
    text = "PRÉ-ORÇAMENTO\nOrigem: A\n\nPRÉ-ORÇAMENTO\nOrigem: São Paulo\nDestino: Curitiba\nItens: cama"
    expect(pre_budget?(text)).to be(true)
    expect(pre_budget?("PRÉ-ORÇAMENTO\nOrigem: A\nPRÉ-ORÇAMENTO\nDestino: B\nItens: cama")).to be(false)
  end

  it 'accepts nothing for blank content' do
    expect(pre_budget?(nil)).to be(false)
    expect(pre_budget?('')).to be(false)
  end
end
