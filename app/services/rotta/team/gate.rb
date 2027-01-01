# The door of every request and of every live event for who is not a lead.
module Rotta::Team::Gate
  module_function

  # nil for the leads and for the other administrators: nothing changes for them.
  def member_of(user)
    return unless user.is_a?(User)

    roles = AccountUser.where(user_id: user.id).pluck(:role)
    return if roles.empty? || roles.include?('administrator')

    RottaTeamMember.find_by(user_id: user.id) || RottaTeamMember.new(status: 'left')
  end

  module Requests
    extend ActiveSupport::Concern

    included do
      before_action :rotta_team_gate
      after_action :rotta_team_clean
    end

    private

    def rotta_team_gate
      @rotta_member = Rotta::Team::Gate.member_of(current_user)
      return if @rotta_member.nil?

      input = params.to_unsafe_h.deep_dup
      rotta_team_keep_hidden
      # A key would open everything from outside the screen.
      by_key = respond_to?(:authenticate_by_access_token?, true) && authenticate_by_access_token?
      reason = @rotta_member.blocked || ('Esta conta só entra pela tela.' if by_key) ||
               Rotta::Team::Access.refusal(@rotta_member.allowed, controller_path, action_name, input, doc: rotta_team_document(input)) ||
               (Rotta::Team::Access::DENIED if rotta_team_private?(input))
      render json: { error: reason, message: reason, code: 'rotta_team' }, status: :forbidden if reason
    end

    # Money and private conversations leave the answer whatever screen asked.
    def rotta_team_clean
      return if @rotta_member.nil? || response.status == 403 || !response.media_type.to_s.include?('json') || response.body.blank?

      cleaned = Rotta::Team::Redaction.clean(JSON.parse(response.body), @rotta_member.allowed,
                                               private: Rotta::Team::Redaction.lead_conversations(@rotta_member.account_id))
      if cleaned.equal?(Rotta::Team::Redaction::GONE)
        response.status = 404
        cleaned = { error: 'Não encontrado.' }
      end
      response.body = cleaned.to_json
    rescue JSON::ParserError
      response.status = 500
      response.body = '{}'
    end

    # What was hidden from them comes back missing when they save a client: it
    # stays as it was instead of being erased.
    def rotta_team_keep_hidden
      return unless controller_path == 'api/v1/accounts/contacts' && action_name == 'update'

      incoming = params[:custom_attributes]
      return unless incoming.respond_to?(:key?)

      incoming.delete(RottaHub::TrailStore::KEY)
      incoming.delete(RottaHub::Payments::KEY)
      profile = incoming[Rotta::TypedProfile::PROFILE_KEY]
      return if @rotta_member.allowed['driver_value'] || !profile.respond_to?(:key?) || incoming.key?(Rotta::TypedProfile::INPUT_KEY)

      stored = Contact.find_by(id: params[:id], account_id: params[:account_id])&.custom_attributes.to_h[Rotta::TypedProfile::PROFILE_KEY].to_h
      stored.slice(*Rotta::Team::Redaction::DRIVER).each { |field, value| profile[field] = value unless profile.key?(field) }
    end

    def rotta_team_document(input)
      return if input['envelope_id'].blank? || input['contact_id'].blank?

      contact = Contact.find_by(id: input['contact_id'], account_id: input['account_id'])
      freights = contact ? Array(RottaHub::TrailStore.value_for(contact)&.dig('freights')) : []
      freights.flat_map { |freight| freight['docs'].to_h.to_a }.find { |_, doc| doc['envelope_id'] == input['envelope_id'].to_s }&.first
    end

    # A conversation or a contact of the leads, asked by its number.
    def rotta_team_private?(input)
      return false if input['account_id'].blank?

      contacts = Contact.where(account_id: input['account_id'])
      ids = [(input['id'] if controller_name == 'contacts'), input['contact_id']].compact_blank
      shown = [(input['id'] if %w[conversations rotta_pickups rotta_calendar conversation_followings].include?(controller_name)), input['conversation_id']]
      shown.concat(Array(input['conversation_ids']).first(50))
      ids.concat(Conversation.where(account_id: input['account_id'], display_id: shown.compact_blank).pluck(:contact_id))
      contacts.where(id: ids).pluck(:phone_number, :identifier).flatten.any? { |value| Rotta::Team::Redaction.lead_phone?(value) }
    end
  end

  # The stream of the whole account carries everything: these people listen only
  # to their own, where each event arrives already cleaned.
  module Room
    def subscribed
      member = Rotta::Team::Gate.member_of(current_user)
      return reject if member&.blocked

      @rotta_member = member
      super
    end

    private

    def ensure_stream
      @rotta_member ? stream_from(pubsub_token) : super
    end
  end

  module Live
    private

    def broadcast_to_members(members, event_name, broadcast_data)
      account_id = broadcast_data[:account_id] || broadcast_data['account_id']
      team = RottaTeamMember.active.where(account_id: account_id).includes(:user).index_by { |member| member.user.pubsub_token }
      super(members - team.keys, event_name, broadcast_data)
      return if team.empty?

      everybody = members.include?("account_#{account_id}")
      private = Rotta::Team::Redaction.lead_conversations(account_id)
      team.each do |token, member|
        next if member.blocked || !(everybody || members.include?(token))

        data = Rotta::Team::Redaction.clean(broadcast_data, member.allowed, private: private)
        super([token], event_name, data) unless data.equal?(Rotta::Team::Redaction::GONE)
      end
    end
  end

  # No notice on the phone of who is out.
  module Push
    def perform
      member = Rotta::Team::Gate.member_of(notification.user)
      super unless member&.blocked
    end
  end
end
