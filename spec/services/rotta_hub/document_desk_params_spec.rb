require 'rails_helper'

# 28/12/2026: file_id and emails were read by the desk and dropped by the
# controller, so no paper could be read one by one and the copy e-mails were
# saved empty.
RSpec.describe RottaHub::DocumentDesk do
  it 'receives from the controller every value it reads' do
    read = Rails.root.join('app/services/rotta_hub/document_desk.rb').read.scan(/params\[:(\w+)\]/).flatten.uniq
    permitted = Rails.root.join('app/controllers/api/v1/accounts/rotta_hub_controller.rb').read[/def document_params.*?\n  end/m]

    expect(read.reject { |name| permitted.match?(/(?::#{name}\b|\b#{name}:)/) }).to eq([])
  end
end
