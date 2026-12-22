# The driver's WhatsApp profile photo. A number can be registered with or
# without the extra 9, so WhatsApp is asked for the registered form first.
# Nothing is sent to the driver.
#
#   { body: "...bytes...", type: 'image/jpeg' }   photo found
#   nil                                            hidden, missing or no answer
module RottaHub
  class DriverPhoto
    FOUND_FOR = 6.hours
    # A driver without a visible photo is not asked again at every opening.
    MISSING_FOR = 30.minutes

    def call(digits)
      key = "rotta_hub:driver_photo:#{digits}"
      cached = Rails.cache.read(key)
      return cached.presence if cached

      photo = fetch(digits)
      Rails.cache.write(key, photo || {}, expires_in: photo ? FOUND_FOR : MISSING_FOR)
      photo
    end

    private

    def fetch(digits)
      check = WhatsappCheck.new.call(digits)
      return if check[:status] == 'missing'

      ContactPhoto.new.call("55#{check[:phone] || digits}")
    end
  end
end
