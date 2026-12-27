require 'rails_helper'

RSpec.describe Rotta::LinkedQuotes::Proof do
  it 'reads a Brazilian phone however it is written' do
    ['11 90000-1101', '+55 (11) 90000-1101', '5511900001101@s.whatsapp.net', '011 90000-1101', '11 0000-1101'].each do |phone|
      expect(described_class.phone_key(phone)).to eq('1100001101')
    end
    expect(described_class.phone_key('90000-1101')).to be_nil
    expect(described_class.phone_key('')).to be_nil
  end

  it 'accepts an approximate name, never a kinship' do
    expect(described_class.name?('Bia', ['Beatriz Teste'])).to be(true)
    expect(described_class.name?('Beatris', ['Beatriz Teste'])).to be(true)
    expect(described_class.name?('Marcos Teste', ['Beatriz Teste'])).to be(false)
    expect(described_class.name?('minha esposa', ['Beatriz Teste'])).to be(false)
  end

  it 'compares cities, and a list of guesses is no answer' do
    known = described_class.place('Santo André/SP', own: true)
    expect(described_class.compare_places(described_class.place('sto andre'), known)).to eq(:same)
    expect(described_class.compare_places(described_class.place('Santo André - RS'), known)).to eq(:other)
    expect(described_class.place('Santo André, Osasco, Campinas')).to be_nil
  end

  it 'never takes a street for the city' do
    ['Rua X, 412, Santo André/SP', 'Santo André, Rua das Acácias 77', 'Rua X, 412, Santo André - SP, 09000-000'].each do |text|
      expect(described_class.place(text, own: true).city).to eq('santo andre')
    end
    expect(described_class.place('Rua X 412 Santo André', own: true)).to be_nil
  end

  it 'takes one exact day inside the pickup dates' do
    ranges = [[Date.new(2027, 1, 18), Date.new(2027, 1, 20)]]
    expect(described_class.same_day?(described_class.days('19/01'), [], ranges)).to be(true)
    expect(described_class.same_day?(described_class.days('19/01/2028'), [], ranges)).to be(false)
    expect(described_class.same_day?(described_class.days('18/01 ou 25/01'), [], ranges)).to be(false)
    expect(described_class.days('janeiro')).to eq([])
  end
end
