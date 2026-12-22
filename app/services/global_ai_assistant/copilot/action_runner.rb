# Does what the agent approved, through the same paths the screens of the chat
# use, and takes it back when they ask to undo.
module GlobalAiAssistant
  module Copilot
    class ActionRunner
      UNDOABLE = %w[etiquetas datas status nome responsavel ia perfil pagamento fixar].freeze
      AI_LOCK_SECONDS = 20

      def initialize(conversation:, user:)
        @conversation = conversation
        @user = user
      end

      # Returns the sentence shown on the card.
      def run(action)
        params = action['params'].to_h
        case action['type']
        when 'etiquetas' then change_labels(add: params['add'], remove: params['remove'], dates: params['dates'])
        when 'datas' then save_dates(params)
        when 'mensagem' then create_message(params['text'], private: false)
        when 'nota' then create_message(params['text'], private: true)
        when 'status' then @conversation.update!(status: params['status'])
        when 'nome' then rename(params['name'])
        when 'responsavel' then @conversation.update!(assignee: account.users.find(params['agent_id']))
        when 'ia' then switch_ai(params['state'])
        when 'perfil' then write_profile(params['fields'])
        when 'pagamento' then mark_payment(params, params['paid'])
        when 'followup' then follow_up(params)
        when 'lembrete' then remind(params['envelope_id'])
        when 'fixar' then follow(params['on'])
        else raise ArgumentError, 'Ação desconhecida.'
        end
      end

      def undo(action)
        raise ArgumentError, 'Esta ação não pode ser desfeita.' unless UNDOABLE.include?(action['type'])

        params = action['params'].to_h
        before = action['before'].to_h
        case action['type']
        when 'etiquetas' then change_labels(add: params['remove'], remove: params['add'])
        when 'datas' then restore_dates(before['dates'])
        when 'status' then @conversation.update!(status: before['status'])
        when 'nome' then rename(before['name'])
        when 'responsavel' then @conversation.update!(assignee: account.users.find_by(id: before['agent_id']))
        when 'ia' then switch_ai(params['state'] == 'active' ? 'blocked' : 'active')
        when 'perfil' then write_profile(before['fields'])
        when 'pagamento' then mark_payment(params, before['paid'])
        when 'fixar' then follow(!params['on'])
        end
      end

      private

      def account = @conversation.account

      def contact = @conversation.contact

      # Only what was asked is added or taken off: a label someone changed in
      # the meantime stays as it is.
      def change_labels(add:, remove:, dates: nil)
        add = Array(add)
        pickup = nil
        @conversation.with_lock do
          labels = (@conversation.label_list.to_a | add) - Array(remove)
          if add.include?(RottaPickup::CLOSED_LABEL)
            values = dates || date_values(@conversation.rotta_pickup || RottaPickup.from_name(@conversation))
            raise ArgumentError, 'Clientes Fechados precisa da data de coleta.' if values.blank?

            pickup = store_dates(values)
            @conversation.rotta_pickup_confirmed = true
          end
          @conversation.update_labels(labels)
        end
        pickup&.broadcast_schedule_change
      ensure
        @conversation.rotta_pickup_confirmed = false
      end

      def save_dates(values)
        unless @conversation.label_list.include?(RottaPickup::CLOSED_LABEL)
          raise ArgumentError, 'O cliente não está mais em Clientes Fechados.'
        end

        pickup = @conversation.with_lock { store_dates(values) }
        pickup.broadcast_schedule_change
      end

      # The note of the pickup is not part of these actions: it stays.
      def store_dates(values)
        RottaPickup.save_for!(@conversation, { note: @conversation.rotta_pickup&.note }.merge(values.symbolize_keys))
      end

      def restore_dates(values)
        raise ArgumentError, 'Não havia data antes desta mudança.' if values.blank?

        save_dates({ 'delivery_on' => nil }.merge(values))
      end

      def date_values(pickup)
        pickup && { starts_on: pickup.starts_on&.iso8601, ends_on: pickup.ends_on&.iso8601, delivery_on: pickup.delivery_on&.iso8601, note: pickup.note }
      end

      def create_message(text, private:)
        Messages::MessageBuilder.new(@user, @conversation, ActionController::Parameters.new(content: text, private: private)).perform
      end

      def rename(name)
        contact.update!(name: name)
        (@conversation.rotta_pickup || return).sync_contact_name!
      end

      def switch_ai(state)
        key = "rotta:ai_pause:#{@conversation.id}"
        request_id = SecureRandom.uuid
        raise ArgumentError, 'A IA desta conversa já está sendo alterada.' unless Redis::Alfred.set(key, request_id, nx: true, ex: AI_LOCK_SECONDS)

        begin
          result = RottaAiStatus::PauseClient.new.set(conversation_id: @conversation.display_id, remote_jid: RottaAiStatus::RemoteJid.for(@conversation),
                                                      state: state, request_id: request_id)
        ensure
          Redis::Alfred.delete_if_equals(key, request_id)
        end
        return unless result[:applied]

        content = "#{@user.available_name.presence || @user.name} #{result[:state] == 'blocked' ? 'desligou' : 'ligou'} a IA para este cliente"
        Conversations::ActivityMessageJob.perform_later(
          @conversation, { account_id: account.id, inbox_id: @conversation.inbox_id, message_type: :activity, content: content }
        )
      end

      def write_profile(fields)
        key = ConversationAi::ProfileService::PROFILE_KEY
        contact.with_lock do
          attributes = contact.custom_attributes.to_h
          profile = (attributes[key].is_a?(Hash) ? attributes[key] : {}).merge(fields.to_h).compact
          # Approved by a person: the automatic reading keeps it like a typed field.
          contact.update!(custom_attributes: Rotta::TypedProfile.stamp(attributes.merge(key => profile), fields.to_h.keys))
        end
      end

      def mark_payment(params, paid)
        RottaHub::PaymentDesk.new(contact, params['freight_id'], user: @user).run({ op: 'mark', stage: params['stage'], paid: paid == true })
      rescue RottaHub::PaymentDesk::Error, RottaHub::Client::Error => e
        raise ArgumentError, e.message
      end

      def follow_up(params)
        FollowUpAdapter.new(account: account, conversation: @conversation, operation: params['operation'], job_id: params['job_id'], hours: params['hours']).call
      rescue RottaFollowUp::AdminClient::Error => e
        raise ArgumentError, e.message
      end

      def remind(envelope_id)
        docs = RottaHub::Payments.freights(contact).flat_map { |freight| freight['docs'].to_h.values }
        raise ArgumentError, 'Este documento não está mais esperando assinatura.' unless docs.any? { |doc| doc['envelope_id'] == envelope_id && doc['can_remind'] }

        RottaHub::Client.new.remind(envelope_id: envelope_id, agent: @user.name)
        Redis::Alfred.set("rotta_hub:reminder:#{account.id}:#{envelope_id}", { at: Time.current.iso8601, agent: @user.name }.to_json, ex: 60.days.to_i)
      rescue RottaHub::Client::Error => e
        raise ArgumentError, e.message
      end

      def follow(on)
        scope = ConversationFollowing.where(account: account, conversation: @conversation)
        on ? scope.first_or_create! : scope.delete_all
        tokens = account.users.filter_map(&:pubsub_token)
        ActionCableBroadcastJob.perform_later(tokens, 'conversation.following_changed', { account_id: account.id, id: @conversation.display_id, following: on })
      end
    end
  end
end
