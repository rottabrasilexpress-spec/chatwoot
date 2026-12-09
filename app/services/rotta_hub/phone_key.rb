# Matches a Chatwoot contact with a hub customer. Brazilian numbers are
# compared on area code + last eight digits, so the same person matches with
# or without the country code and with or without the mobile ninth digit
# (WhatsApp still reports some older numbers without it). The hub applies the
# same rule in app/api/integrations/chatwoot/_lib/trail.ts.
module RottaHub
  module PhoneKey
    module_function

    # Chatwoot phones are E.164: only +55 numbers can belong to the hub.
    def for_contact(phone_number)
      digits = phone_number.to_s.gsub(/\D/, '')
      return nil unless digits.start_with?('55') && digits.length.between?(12, 13)

      build(digits[2..])
    end

    # Hub phones are stored as 10-11 local digits; accept a 55 prefix too.
    def for_hub(phone)
      digits = phone.to_s.gsub(/\D/, '')
      digits = digits[2..] if digits.length >= 12 && digits.start_with?('55')
      build(digits)
    end

    def build(local_digits)
      return nil unless local_digits.length.between?(10, 11)

      "#{local_digits[0, 2]}#{local_digits[-8..]}"
    end

    # SQL LIKE pattern that narrows contacts before the exact Ruby check.
    def like_pattern(key)
      "+55#{key[0, 2]}%#{key[-8..]}"
    end
  end
end
