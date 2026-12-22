# What the agent decided about one card: approve, refuse or undo. The state
# lives in the answer itself and changes under a lock, so two clicks (or two
# screens) never do the same thing twice.
module GlobalAiAssistant
  module Copilot
    class Decision
      include Events::Types

      MAX_AGE = 2.days
      EDITABLE = %w[mensagem nota].freeze

      def initialize(message:, user:)
        @message = message
        @user = user
        @conversation = message.copilot_thread.private_conversation
      end

      def call(action_id:, decision:, text: nil)
        case decision
        when 'approve' then approve(action_id, text)
        when 'reject' then change(action_id, from: %w[pending failed]) { |action| action.merge('state' => 'rejected') }
        when 'undo' then undo(action_id)
        else raise ArgumentError, 'Decisão inválida.'
        end
        broadcast
        @message
      end

      private

      def approve(action_id, text)
        raise ArgumentError, 'Esta proposta é antiga. Peça de novo para a IA conferir como está hoje.' if @message.created_at < MAX_AGE.ago

        action = change(action_id, from: %w[pending failed]) { |item| edited(item, text).merge('state' => 'running').except('error') }
        perform(action, done: 'done') { |runner| runner.run(action) }
      end

      def undo(action_id)
        action = change(action_id, from: %w[done]) do |item|
          raise ArgumentError, 'Esta ação não pode ser desfeita.' unless ActionRunner::UNDOABLE.include?(item['type'])

          item.merge('state' => 'running')
        end
        perform(action, done: 'undone', failed: 'done') { |runner| runner.undo(action) }
      end

      def perform(action, done:, failed: 'failed')
        yield ActionRunner.new(conversation: @conversation, user: @user)
      rescue StandardError => e
        reason = e.is_a?(ArgumentError) || e.is_a?(ActiveRecord::RecordInvalid) ? e.message : 'Não deu certo agora. Tente de novo.'
        Rails.logger.warn("[Copilot::Decision] type=#{action['type']} error=#{e.class}")
        finish(action, 'state' => failed, 'error' => reason.to_s.sub(/\AValidation failed: /, '').first(300))
      else
        finish(action, 'state' => done, 'by' => @user.name, 'at' => Time.current.to_i)
        record(action, done)
      end

      # Runs after the card is settled: a failure here must never make a
      # message that was already sent look like one to send again.
      def record(action, state)
        audit(action, state)
        learn(action) if state == 'done'
      rescue StandardError => e
        Rails.logger.warn("[Copilot::Decision] registro error=#{e.class}")
      end

      def finish(action, values)
        change(action['id'], from: %w[running]) { |item| item.except('error').merge(values) }
      end

      def edited(action, text)
        text = text.to_s.strip
        return action if text.empty? || !EDITABLE.include?(action['type']) || text == action.dig('params', 'text')
        raise ArgumentError, 'O texto é longo demais.' if text.length > Proposals::MAX_TEXT

        action.merge('original' => action['original'] || action.dig('params', 'text'), 'params' => action['params'].merge('text' => text))
      end

      # Yields the card as it is now and saves what the block returns.
      def change(action_id, from:)
        @message.with_lock do
          actions = Array(@message.message['actions']).map(&:deep_dup)
          index = actions.index { |item| item['id'] == action_id }
          raise ArgumentError, 'Esta ação não existe mais.' unless index
          raise ArgumentError, 'Esta ação já foi resolvida.' unless from.include?(actions[index]['state'])

          actions[index] = yield(actions[index])
          @message.update!(message: @message.message.merge('actions' => actions))
          actions[index]
        end
      end

      # What the agent changed before sending teaches how they like to write.
      def learn(action)
        Rotta::CopilotLearnJob.perform_later(@message.id, action['id']) if action['original'].present?
      end

      def audit(action, state)
        return unless defined?(Enterprise::AuditLog)

        Enterprise::AuditLog.create!(
          action: 'conversation_ai_action', auditable: @conversation, associated: @conversation.account, user: @user, username: @user.email,
          audited_changes: { source: 'conversation_ai', action: action['type'], state: state, conversation_display_id: @conversation.display_id,
                             params: action['params'], before: action['before'] }.deep_stringify_keys
        )
      end

      def broadcast
        Rails.configuration.dispatcher.dispatch(COPILOT_MESSAGE_CREATED, Time.zone.now, copilot_message: @message.reload)
      end
    end
  end
end
