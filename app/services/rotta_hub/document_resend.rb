# "Reenviar" of a contract or an inventory whose deadline passed: the hub sends
# the same PDF to the same people with a new link. Only a document shown on this
# client's trail, and always to the WhatsApp of the conversation.
module RottaHub
  class DocumentResend
    # ClickSign takes some seconds for each signer; the hub answers at the end.
    TIMEOUT_SECONDS = 115

    def initialize(account, contact, envelope_id, agent:)
      @account = account
      @contact = contact
      @envelope_id = envelope_id
      @agent = agent
    end

    # Whether it may go out, and to whom. Nothing is sent.
    def check
      ensure_expired!
      Client.new.resend_document(**order, check: true).slice('people', 'deadline_at')
    end

    def call
      ensure_expired!
      sent = Client.new(timeout: TIMEOUT_SECONDS).resend_document(**order)
      refresh_trail
      sent.slice('envelope_id', 'sent_at', 'deadline_at')
    end

    private

    def order
      { envelope_id: @envelope_id, contact_phone: @contact.phone_number.to_s, agent: @agent }
    end

    def ensure_expired!
      docs = Array(TrailStore.value_for(@contact)&.dig('freights')).flat_map { |freight| freight['docs'].to_h.values }
      return if docs.any? { |doc| doc['envelope_id'] == @envelope_id && doc['state'] == 'expired' }

      raise Client::Error, 'Este documento não está mais vencido. Atualize a página e confira.'
    end

    # The document is already out: a slow answer here is no reason to say it failed.
    def refresh_trail
      Sync.new(@account).sync_contact!(@contact)
    rescue StandardError => e
      Rails.logger.warn("[rotta_hub] trail after resend: #{e.class}")
    end
  end
end
