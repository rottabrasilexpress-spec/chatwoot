# WhatsApp-style preview of a link in a message: title, description, site and
# picture, read from the page's Open Graph / Twitter / HTML tags. Pages are
# fetched through SafeFetch (no private network, size and time limits) and
# kept for a day, so a conversation full of links costs one request each.
#
#   RottaHub::LinkPreview.new.call(url)
#   # => { url:, title:, description:, site:, image: } or nil
#   RottaHub::LinkPreview.new.image(url)
#   # => { body:, type: } the preview's picture, or nil
module RottaHub
  class LinkPreview
    CACHE_TTL = 1.day
    PAGE_MAX_BYTES = 1.5.megabytes
    IMAGE_MAX_BYTES = 3.megabytes
    TIMEOUT_SECONDS = 6
    USER_AGENT = 'Mozilla/5.0 (compatible; WhatsApp/2.24; +https://www.whatsapp.com) RottaWoot-LinkPreview'.freeze
    HTML_TYPES = %w[text/html application/xhtml+xml].freeze

    def call(url)
      url = normalize(url)
      return unless url

      Rails.cache.fetch(cache_key('page', url), expires_in: CACHE_TTL, skip_nil: true) { read_page(url) }
    end

    # Only the picture a preview of this page named is fetched, never an
    # arbitrary URL from the browser.
    def image(url)
      image_url = call(url)&.dig(:image)
      return if image_url.blank?

      Rails.cache.fetch(cache_key('image', image_url), expires_in: CACHE_TTL, skip_nil: true) { read_image(image_url) }
    end

    private

    def normalize(url)
      uri = URI.parse(url.to_s.strip)
      return unless uri.is_a?(URI::HTTP) && uri.host.present? && url.to_s.length <= 2000

      uri.fragment = nil
      uri.to_s
    rescue URI::InvalidURIError
      nil
    end

    def cache_key(kind, url)
      "rotta_hub:link_preview:#{kind}:#{Digest::SHA256.hexdigest(url)}"
    end

    def read_page(url)
      body = nil
      final_url = url
      SafeFetch.fetch(url, max_bytes: PAGE_MAX_BYTES, read_timeout: TIMEOUT_SECONDS,
                           headers: { 'User-Agent' => USER_AGENT, 'Accept' => 'text/html,application/xhtml+xml',
                                      'Accept-Language' => 'pt-BR,pt;q=0.9' },
                           allowed_content_type_prefixes: [], allowed_content_types: HTML_TYPES) do |result|
        body = result.tempfile.read
      end
      return if body.blank?

      parse(Nokogiri::HTML(body.force_encoding('UTF-8').scrub), final_url)
    rescue SafeFetch::Error, StandardError
      nil
    end

    def parse(doc, url)
      title = meta(doc, 'og:title', 'twitter:title').presence || doc.at_xpath('//title')&.text
      description = meta(doc, 'og:description', 'twitter:description', 'description')
      image = absolute(meta(doc, 'og:image:secure_url', 'og:image', 'twitter:image', 'twitter:image:src'), url)
      site = meta(doc, 'og:site_name').presence || URI.parse(url).host.to_s.delete_prefix('www.')
      return if title.blank? && description.blank? && image.blank?

      { url: url, title: clean(title, 160), description: clean(description, 300), site: clean(site, 80),
        image: image }.compact_blank
    end

    def meta(doc, *names)
      names.each do |name|
        node = doc.at_css(%(meta[property="#{name}"])) || doc.at_css(%(meta[name="#{name}"]))
        value = node&.[]('content').to_s.strip
        return value if value.present?
      end
      nil
    end

    def absolute(value, base)
      return if value.blank?

      uri = URI.join(base, value.strip)
      uri.is_a?(URI::HTTP) ? uri.to_s : nil
    rescue URI::Error
      nil
    end

    def clean(value, limit)
      text = value.to_s.gsub(/\s+/, ' ').strip
      return if text.blank?

      CGI.unescapeHTML(text).truncate(limit)
    end

    def read_image(image_url)
      result_body = nil
      result_type = nil
      SafeFetch.fetch(image_url, max_bytes: IMAGE_MAX_BYTES, read_timeout: TIMEOUT_SECONDS,
                                 headers: { 'User-Agent' => USER_AGENT },
                                 allowed_content_type_prefixes: ['image/']) do |result|
        result_body = result.tempfile.read
        result_type = result.content_type
      end
      return if result_body.blank? || result_type.to_s.include?('svg')

      { body: result_body, type: result_type }
    rescue SafeFetch::Error, StandardError
      nil
    end
  end
end
