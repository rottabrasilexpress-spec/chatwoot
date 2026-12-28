require 'rails_helper'

RSpec.describe RottaHub::ClientPaper do
  let(:conversation) { create(:conversation) }
  let(:reader) { instance_double(RottaHub::PaperReader) }
  let(:paper) { described_class.new(conversation, reader: reader) }
  let(:message) { create(:message, conversation: conversation, account: conversation.account, message_type: :incoming) }
  let(:file) { RottaHub::ContractDraft::Document.new(bytes: '%PDF', name: 'cnh.pdf', content_type: 'application/pdf', size: 4) }

  before do
    allow(RottaHub::ContractDraft).to receive(:documents_for).and_return([file])
    allow(RottaHub::ContractDraft).to receive(:new).and_return(instance_double(RottaHub::ContractDraft, create: SecureRandom.uuid))
    allow(RottaHub::Client).to receive(:new).and_return(instance_double(RottaHub::Client, document: { 'name' => 'MARINA EXEMPLO' }))
  end

  it 'prepares the contract when the document arrives, without its data on the conversation' do
    allow(reader).to receive(:kind).and_return('cnh')
    paper.arrived!(message)
    expect(paper.ready['reading']).to eq('name' => 'MARINA EXEMPLO')
    expect(conversation.reload.additional_attributes[described_class::KEY]).to include('kind' => 'cnh', 'message_ids' => [message.id])
    expect(conversation.additional_attributes.to_json).not_to include('MARINA')
  end

  it 'looks among what the client sent, and asks the database in a way it accepts' do
    allow(reader).to receive(:kind).and_return('cnh')
    message.attachments.create!(account: conversation.account, file_type: :file, file: Rack::Test::UploadedFile.new(StringIO.new('%PDF'), 'application/pdf', original_filename: 'cnh.pdf'))
    create(:message, conversation: conversation, account: conversation.account, message_type: :incoming)
    expect(RottaHub::ContractDraft.with_files(conversation.messages).to_a).to eq([message])
    expect(paper.find!['message_ids']).to eq([message.id])
  end

  it 'leaves a photo of furniture alone' do
    allow(reader).to receive(:kind).and_return('outro')
    expect(paper.arrived!(message)).to be_nil
    expect(conversation.reload.additional_attributes).not_to have_key(described_class::KEY)
  end
end
