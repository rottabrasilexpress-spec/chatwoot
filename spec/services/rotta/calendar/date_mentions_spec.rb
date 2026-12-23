require 'rails_helper'

RSpec.describe Rotta::Calendar::DateMentions do
  let(:wednesday) { Time.zone.parse('2026-12-23 15:00:00 -03:00') }

  {
    'sua coleta vai ser dia 28' => true,
    'consegue amanhã cedo?' => true,
    'na segunda ele passa aí' => true,
    'dia 9 de janeiro' => true,
    'pode ser, obrigada!' => false,
    'são 12 caixas' => false
  }.each do |text, expected|
    it "finds a day in #{text.inspect}: #{expected}" do
      expect(described_class.any?(text, wednesday)).to be(expected)
    end
  end
end
