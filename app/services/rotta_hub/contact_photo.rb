# The contact's WhatsApp profile photo in full size. Chatwoot stores only the
# 96px preview WhatsApp hands out with messages; the full photo comes from the
# Rotta Uazapi instance (POST /chat/details with preview: false). Nothing is
# sent to the contact.
#
#   { body: "...bytes...", type: 'image/jpeg' }   photo found
#   nil                                            hidden, missing or no answer
module RottaHub
  class ContactPhoto
    PATH = '/chat/details'.freeze
    TIMEOUT_SECONDS = 8
    MAX_BYTES = 5.megabytes
    # Only WhatsApp's own media hosts are fetched.
    PHOTO_HOST = /(\A|\.)whatsapp\.net\z/

    def call(phone)
      digits = phone.to_s.gsub(/\D/, '')
      return if digits.length < 10 || headers['token'].blank?

      url = photo_url(digits)
      return if url.blank?

      download(url)
    rescue StandardError
      nil
    end

    private

    def photo_url(digits)
      response = HTTParty.post("#{base_url}#{PATH}", headers: headers,
                                                     body: { number: digits, preview: false }.to_json,
                                                     timeout: TIMEOUT_SECONDS)
      return unless response.success?

      body = response.parsed_response
      body = JSON.parse(body) if body.is_a?(String)
      return unless body.is_a?(Hash)

      body.values_at('image', 'profilePicUrl', 'imagePreview').find { |value| value.to_s.start_with?('https://') }
    end

    def download(url)
      uri = URI.parse(url)
      return unless uri.is_a?(URI::HTTPS) && uri.host.to_s.match?(PHOTO_HOST)

      response = HTTParty.get(url, timeout: TIMEOUT_SECONDS)
      type = response.headers['content-type'].to_s.split(';').first.to_s
      return unless response.success? && type.start_with?('image/') && response.body.bytesize.between?(1, MAX_BYTES)

      { body: response.body, type: type }
    end

    def base_url
      ENV.fetch('ROTTABRASIL_UAZAPI_BASE_URL', 'https://transportadoras.uazapi.com').delete_suffix('/')
    end

    def headers
      token = ENV['ROTTABRASIL_UAZAPI_TOKEN'].presence || ENV['ROTTABRASIL_UAZAPI_INSTANCE_TOKEN'].presence
      { 'Accept' => 'application/json', 'Content-Type' => 'application/json', 'token' => token }
    end
  end
end
