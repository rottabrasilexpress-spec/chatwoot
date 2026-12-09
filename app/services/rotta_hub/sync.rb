# Pulls signature trails from the hub and stores them on the matching
# Chatwoot contacts.
#
# - sync_keys!: realtime path, the hub reported that these phones changed.
# - sync_all!:  safety net every few minutes and the initial backfill of the
#               clients already registered in the hub.
# - sync_contact!: first time an agent opens a contact the trail never saw.
module RottaHub
  class Sync
    def initialize(account, client: Client.new)
      @account = account
      @client = client
    end

    def sync_keys!(keys)
      keys = keys.compact.uniq
      return if keys.empty?

      result = @client.trails(keys)
      keys.each do |key|
        contacts_for_key(key).each { |contact| store(contact, result.dig('phones', key), result) }
      end
    end

    def sync_all!
      result = @client.all_trails
      phones = result['phones'].to_h
      ids_by_key = contact_ids_by_key
      phones.each do |key, freights|
        ids = ids_by_key[key]
        next if ids.blank?

        @account.contacts.where(id: ids).find_each { |contact| store(contact, freights, result) }
      end

      # The hub no longer knows these numbers (customer removed or phone
      # changed): show them as not registered.
      @account.contacts.where("custom_attributes -> '#{TrailStore::KEY}' ->> 'linked' = 'true'").find_each do |contact|
        store(contact, [], result) unless phones.key?(PhoneKey.for_contact(contact.phone_number))
      end
    end

    def sync_contact!(contact)
      key = PhoneKey.for_contact(contact.phone_number)
      return TrailStore.new(contact, freights: [], generated_at: nil, notify: false).save! if key.blank?

      result = @client.trails([key])
      store(contact, result.dig('phones', key), result)
    end

    private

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
