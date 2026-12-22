require 'rails_helper'

RSpec.describe ConversationAi::ResponseJob, type: :job do
  let(:job) { described_class.new }
  let(:account) { create(:account) }
  let(:user) { create(:user, account: account, role: :administrator) }
  let(:conversation) { create(:conversation, account: account) }
  let(:thread) { create(:captain_copilot_thread, account: account, user: user, private_conversation: conversation) }
  let(:question) do
    thread.copilot_messages.create!(message_type: :user, message: { content: 'Resumo do frete', author_id: user.id })
  end
  let(:answer) do
    { content: 'Aqui está.', model: 'modelo', lessons: [],
      texts: [{ 'id' => 't1', 'title' => 'Resumo', 'audience' => 'equipe', 'body' => 'Texto' }],
      actions: [{ 'id' => 'a1', 'type' => 'nota', 'state' => 'pending', 'params' => { 'text' => 'Nota' } }] }
  end
  let(:agent) { instance_double(GlobalAiAssistant::Copilot::Agent, call: answer) }

  def run(user_id: user.id)
    job.perform(copilot_thread_id: thread.id, user_id: user_id, request_message_id: question.id, message: question.message['content'])
  end

  before { allow(GlobalAiAssistant::Copilot::Agent).to receive(:new).and_return(agent) }

  it 'saves one answer with its texts and actions when the job runs twice' do
    2.times { run }

    expect(agent).to have_received(:call).once
    saved = thread.copilot_messages.assistant.sole.message
    expect(saved).to include('content' => 'Aqui está.', 'in_reply_to' => question.id)
    expect(saved['texts'].sole).to include('body' => 'Texto')
    expect(saved['actions'].sole).to include('state' => 'pending')
  end

  it 'does nothing in the conversation before the agent approves' do
    expect { run }.not_to(change { conversation.messages.count })
  end

  it 'ignores a job whose user does not own the history' do
    peer = create(:user, account: account, role: :administrator)
    run(user_id: peer.id)

    expect(agent).not_to have_received(:call)
    expect(thread.copilot_messages.assistant).to be_empty
  end

  it 'says it failed instead of leaving the question without an answer' do
    allow(agent).to receive(:call).and_raise(RuntimeError, 'sem resposta')
    run

    expect(thread.copilot_messages.assistant.sole.message).to include(
      'content' => GlobalAiAssistant::Copilot::Agent::FAILURE, 'consultation_status' => 'failed'
    )
  end
end
