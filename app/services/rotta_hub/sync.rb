# Pulls signature trails from the hub and stores them on the matching
# Chatwoot contacts.
#
# - sync_keys!: realtime path, the hub reported that these phones changed.
# - sync_all!:  safety net every few minutes and the initial backfill of the
#               clients already registered in the hub.
# - sync_contact!: first time an agent opens a contact the trail never saw.
module RottaHub
  class Sync
    # Clients leave the hub one at a time. More than this share gone at once is
    # an incomplete answer, not a real removal.
    MASS_LOSS_MINIMUM = 5
    MASS_LOSS_SHARE = 0.25

    def initialize(account, client: Client.new)
      @account = account
      @client = client
    end

    def sync_keys!(keys)
      keys = keys.compact.uniq
      return if keys.empty?

      result = @client.trails(keys)
      phones = result['phones'].to_h
      keys.each do |key|
        # The hub answers every number asked, with [] when it does not know it.
        # A missing one is an incomplete answer: the stored trail stays.
        next warn_incomplete('aviso sem o numero pedido') unless phones.key?(key)

        contacts_for_key(key).each { |contact| store(contact, phones[key], result) }
      end
    end

    def sync_all!
      result = @client.all_trails
      phones = result['phones'].to_h
      # "ok" with no client at all is a hub problem: nothing is touched.
      return warn_incomplete('lista vazia') if phones.empty?

      ids_by_key = contact_ids_by_key
      phones.each do |key, freights|
        ids = ids_by_key[key]
        next if ids.blank?

        @account.contacts.where(id: ids).find_each { |contact| store(contact, freights, result) }
      end

      unlink_missing(phones, result)
    end

    def sync_contact!(contact)
      key = PhoneKey.for_contact(contact.phone_number)
      return TrailStore.new(contact, freights: [], generated_at: nil, notify: false).save! if key.blank?

      result = @client.trails([key])
      store(contact, result.dig('phones', key), result)
    end

    private

    # The hub no longer knows these numbers (customer removed or phone
    # changed): show them as not registered.
    def unlink_missing(phones, result)
      linked = @account.contacts.where("custom_attributes -> '#{TrailStore::KEY}' ->> 'linked' = 'true'").pluck(:id, :phone_number)
      missing = linked.reject { |_id, phone| phones.key?(PhoneKey.for_contact(phone)) }.map(&:first)
      return if missing.empty?
      if missing.size > MASS_LOSS_MINIMUM && missing.size > linked.size * MASS_LOSS_SHARE
        return warn_incomplete("#{missing.size} de #{linked.size} clientes sumiram de uma vez")
      end

      @account.contacts.where(id: missing).find_each { |contact| store(contact, [], result) }
    end

    def warn_incomplete(reason)
      Rails.logger.error("[RottaHub::Sync] resposta incompleta do hub (#{reason}); a trilha guardada foi mantida.")
      nil
    end

    def store(contact, freights, result)
      TrailStore.new(contact, freights: freights, generated_at: result['generated_at']).save!
    end

    def contacts_for_key(key)
      @account.contacts.where('phone_number LIKE ?', PhoneKey.like_pattern(key)).select do |contact|
        PhoneKey.for_contact(contact.phone_number) == key
      end
    end

    def contact_ids_by_key
      @account.contacts.where("phone_number LIKE '+55%'").pluck(:id, :phone_number).each_with_object({}) do |(id, phone), map|
        key = PhoneKey.for_contact(phone)
        (map[key] ||= []) << id if key
      end
    end
  end
end
