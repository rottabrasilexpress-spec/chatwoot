module RottaFollowUp
  # Builds the operator-facing alerts shown as a banner in the dashboard.
  # It combines the follow-up queue health reported by the n8n worker with the
  # WhatsApp (Uazapi) connection state, so a stalled queue or a dropped
  # connection is visible inside Chatwoot without depending on WhatsApp itself.
  class Alerts
    CACHE_TTL = 60.seconds
    STALL_AFTER = 10.minutes
    STUCK_AFTER_MINUTES = 10
    WHATSAPP_GRACE = 90.seconds
    WHATSAPP_STREAK_GAP = 6.minutes
    TIME_ZONE = 'America/Sao_Paulo'.freeze
    # The worker only dispatches between 07:00 and 21:00. Right after the window
    # opens, the last activity is naturally from the previous evening.
    WINDOW_OPENS_AT = [7, 15].freeze
    WINDOW_CLOSES_AT = 21
    DEFAULT_UAZAPI_BASE_URL = 'https://transportadoras.uazapi.com'.freeze

    def self.cached(account_id)
      Rails.cache.fetch("rotta_follow_up:alerts:v1:#{account_id}", expires_in: CACHE_TTL, race_condition_ttl: 10.seconds) do
        new(account_id).call
      end
    end

    def initialize(account_id, now: Time.current, health_fetcher: nil, whatsapp_fetcher: nil, state_store: Rails.cache)
      @account_id = account_id
      @now = now
      @health_fetcher = health_fetcher || method(:fetch_health)
      @whatsapp_fetcher = whatsapp_fetcher || method(:fetch_whatsapp_status)
      @state_store = state_store
    end

    def call
      alerts = whatsapp_alerts + queue_alerts
      { 'ok' => true, 'alerts' => alerts, 'checked_at' => @now.iso8601 }
    end

    private

    # Uazapi reports "connecting" for a few seconds whenever the socket
    # reconnects, and a single read during that window used to raise a critical
    # banner while messages kept flowing. Only a disconnection seen on reads that
    # span WHATSAPP_GRACE becomes an alert; one connected read clears it.
    def whatsapp_alerts
      status = @whatsapp_fetcher.call
      return [] if status.nil?

      if status == 'connected'
        @state_store.delete(whatsapp_down_key)
        return []
      end

      down_since = whatsapp_down_since
      return [] if @now - down_since < WHATSAPP_GRACE

      minutes = ((@now - down_since) / 60).floor
      [alert('whatsapp_disconnected', 'critical',
             "O WhatsApp da Rotta está desconectado há #{minutes} #{minutes == 1 ? 'minuto' : 'minutos'}. " \
             'Os follow-ups e as mensagens não serão enviados até reconectar.')]
    end

    # Start of the current run of disconnected reads. A run with no read for
    # WHATSAPP_STREAK_GAP is over, so an old blip never counts toward a new one.
    def whatsapp_down_since
      state = @state_store.read(whatsapp_down_key)
      since = parse_time(state['since']) if state.is_a?(Hash)
      seen = parse_time(state['seen']) if state.is_a?(Hash)
      since = @now if since.nil? || seen.nil? || seen < @now - WHATSAPP_STREAK_GAP || since > @now
      @state_store.write(whatsapp_down_key, { 'since' => since.iso8601, 'seen' => @now.iso8601 }, expires_in: 1.day)
      since
    end

    def whatsapp_down_key
      "rotta_follow_up:whatsapp_down:v1:#{@account_id}"
    end

    def queue_alerts
      health = @health_fetcher.call
      unless health.is_a?(Hash)
        return [alert('queue_unreachable', 'warning',
                      'Não foi possível consultar a fila de follow-up agora. Se continuar, verifique o n8n.')]
      end

      [stuck_alert(health), stalled_alert(health), failed_alert(health)].compact
    end

    def stuck_alert(health)
      stuck = health['stuck'].to_i
      return if stuck.zero?

      alert('queue_stuck', 'critical',
            "#{pluralize_follow_ups(stuck)} #{stuck == 1 ? 'está travado' : 'estão travados'} em envio há mais de #{STUCK_AFTER_MINUTES} minutos.",
            count: stuck)
    end

    def stalled_alert(health)
      due = health['due_pending'].to_i
      return if due.zero? || !inside_dispatch_window?

      oldest_due_at = parse_time(health['oldest_due_at'])
      return if oldest_due_at.nil? || oldest_due_at > @now - STALL_AFTER

      last_activity_at = parse_time(health['last_activity_at'])
      return if last_activity_at && last_activity_at > @now - STALL_AFTER

      idle = last_activity_at ? " e nada foi processado há #{((@now - last_activity_at) / 60).floor} minutos" : ''
      alert('queue_stalled', 'critical',
            "A fila de follow-up parou: #{pluralize_follow_ups(due)} #{due == 1 ? 'aguarda' : 'aguardam'} envio#{idle}.",
            count: due)
    end

    def failed_alert(health)
      failed = health['failed_send_24h'].to_i
      return if failed.zero?

      alert('send_failed', 'critical',
            "#{pluralize_follow_ups(failed)} #{failed == 1 ? 'falhou' : 'falharam'} no envio nas últimas 24 horas.",
            count: failed)
    end

    def alert(key, severity, message, count: nil)
      { 'key' => key, 'severity' => severity, 'message' => message, 'count' => count }.compact
    end

    def pluralize_follow_ups(count)
      count == 1 ? '1 follow-up' : "#{count} follow-ups"
    end

    def inside_dispatch_window?
      local = @now.in_time_zone(TIME_ZONE)
      opens = local.change(hour: WINDOW_OPENS_AT[0], min: WINDOW_OPENS_AT[1])
      closes = local.change(hour: WINDOW_CLOSES_AT, min: 0)
      local >= opens && local < closes
    end

    def parse_time(value)
      return if value.blank?

      Time.iso8601(value.to_s)
    rescue ArgumentError, TypeError
      nil
    end

    def fetch_health
      response = AdminClient.request(action: 'health', account_id: @account_id)
      return unless response.success?

      response.body['health']
    rescue AdminClient::Error => e
      Rails.logger.warn("[RottaFollowUp::Alerts] health unavailable: #{e.message}")
      nil
    end

    # Returns the instance status string, or nil when it cannot be determined
    # (no credentials or a transient error): an unknown state never raises a
    # false "disconnected" alarm.
    def fetch_whatsapp_status
      token = ENV['ROTTABRASIL_UAZAPI_TOKEN'].presence || ENV['ROTTABRASIL_UAZAPI_INSTANCE_TOKEN'].presence
      return if token.blank?

      base = ENV.fetch('ROTTABRASIL_UAZAPI_BASE_URL', DEFAULT_UAZAPI_BASE_URL).to_s.delete_suffix('/')
      response = HTTParty.get("#{base}/instance/status", headers: { 'token' => token, 'Accept' => 'application/json' }, timeout: 10)
      return unless response.code.to_i == 200

      body = response.parsed_response
      return unless body.is_a?(Hash)
      # The live socket state wins over the instance record, which lags behind.
      return 'connected' if body.dig('status', 'connected') == true

      body.dig('instance', 'status').presence
    rescue StandardError => e
      Rails.logger.warn("[RottaFollowUp::Alerts] whatsapp status unavailable: #{e.class}")
      nil
    end
  end
end
