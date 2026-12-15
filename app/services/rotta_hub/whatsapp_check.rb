# Asks WhatsApp, through the Rotta Uazapi instance, whether a Brazilian number
# has an account (POST /chat/check). Nothing is sent to the number.
#
#   { status: 'found', phone: '4891721470', name: '...' }  account exists
#   { status: 'missing' }                                   no WhatsApp account
#   { status: 'unknown' }                                   Uazapi did not answer
#
# 'phone' is the number as WhatsApp registered it (with or without the extra 9),
# so the inventory keeps the form that really reaches the driver.
module RottaHub
  class WhatsappCheck
    PATH = '/chat/check'.freeze
    TIMEOUT_SECONDS = 8

    def call(digits)
      return { status: 'unknown' } if headers['token'].blank?

      response = HTTParty.post("#{base_url}#{PATH}", headers: headers, body: { numbers: ["55#{digits}"] }.to_json,
                                                     timeout: TIMEOUT_SECONDS)
      return { status: 'unknown' } unless response.success?

      entry = Array(parsed(response)).find { |item| item.is_a?(Hash) }
      return { status: 'unknown' } unless entry

      found = entry.values_at('isInWhatsapp', 'isInWhatsApp', 'exists', 'onWhatsApp').compact.first
      return { status: 'unknown' } if found.nil?
      return { status: 'missing' } unless found == true

      { status: 'found', phone: registered_phone(entry, digits), name: entry['verifiedName'].to_s.presence }.compact
    rescue StandardError
      { status: 'unknown' }
    end

    private

    def parsed(response)
      body = response.parsed_response
      body = JSON.parse(body) if body.is_a?(String)
      body.is_a?(Hash) ? (body['numbers'] || body['data'] || body['result'] || [body]) : body
    end

    def registered_phone(entry, digits)
      jid = entry['jid'].to_s.split('@').first.to_s.gsub(/\D/, '')
      national = jid.sub(/\A55(?=\d{10,11}\z)/, '')
      national.match?(/\A[1-9][1-9]\d{8,9}\z/) ? national : digits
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
