require 'json'

# Warnings for a move route, shown under the map in the chat. Only facts that
# come from map data, never a guess:
# - Google Routes: ferry crossings in the turn-by-turn steps, Google's own
#   route warnings (tolls are never shown).
# - OpenStreetMap (Overpass): streets the truck actually drives along (not
#   just crosses) that are mapped as unpaved, closed to trucks, or with a
#   height, weight or length limit; and, at the pickup and delivery, the kind
#   of street and its mapped parking rules.
# Every warning names its source. OSM can be incomplete, so no warning does
# not prove there is no restriction; the page says so.
module RottaHub
  class RouteInsights
    ROUTES_ENDPOINT = 'https://routes.googleapis.com/directions/v2:computeRoutes'.freeze
    ROUTES_FIELDS = %w[
      routes.warnings
      routes.polyline.encodedPolyline
      routes.legs.steps.navigationInstruction
    ].join(',').freeze
    OVERPASS_ENDPOINTS = %w[
      https://overpass-api.de/api/interpreter
      https://overpass.private.coffee/api/interpreter
      https://overpass.kumi.systems/api/interpreter
    ].freeze
    FERRY = /\b(balsa|ferry|travessia|barca)\b/i
    UNPAVED = 'unpaved|dirt|gravel|fine_gravel|ground|earth|sand|mud|compacted|grass|pebblestone|rock'.freeze
    MAIN_ROADS = %w[motorway trunk primary secondary motorway_link trunk_link primary_link].freeze
    ROAD_NAMES = {
      'motorway' => 'rodovia', 'trunk' => 'via expressa', 'primary' => 'avenida principal',
      'secondary' => 'via arterial', 'motorway_link' => 'acesso de rodovia', 'trunk_link' => 'acesso de via expressa',
      'primary_link' => 'acesso de avenida principal'
    }.freeze
    ON_ROUTE_METERS = 20
    MIN_UNPAVED_METERS = 200
    MIN_RESTRICTED_METERS = 40
    END_RADIUS = 25
    CORE_KM = 15
    MIDDLE_STEP_METERS = 400
    MAX_QUERY_POINTS = 1500
    USER_AGENT = 'RottaWoot route warnings'.freeze

    def initialize(origin:, destination:)
      @origin = origin
      @destination = destination
    end

    def call
      steps, google_warnings, polyline = google_route
      warnings = google_facts(steps, google_warnings)
      warnings += osm_facts(polyline) if polyline.size >= 2
      { 'warnings' => warnings.first(10), 'sources' => %w[Google OpenStreetMap], 'osm' => @osm_status || 'skipped', 'osm_notes' => Array(@osm_notes).uniq.first(6) }
    end

    private

    # ---------- Google ----------

    def google_route
      api_key = ENV['GOOGLE_ROUTES_API_KEY'].presence
      return [[], [], []] if api_key.blank?

      response = HTTParty.post(
        ROUTES_ENDPOINT,
        query: { key: api_key },
        headers: { 'Content-Type' => 'application/json', 'X-Goog-FieldMask' => ROUTES_FIELDS },
        body: {
          origin: { address: @origin }, destination: { address: @destination },
          travelMode: 'DRIVE', languageCode: 'pt-BR', units: 'METRIC'
        }.to_json,
        timeout: 15
      )
      route = response.parsed_response.is_a?(Hash) ? response.parsed_response.dig('routes', 0) : nil
      return [[], [], []] unless response.success? && route

      steps = Array(route['legs']).flat_map { |leg| Array(leg['steps']) }.map do |step|
        { 'text' => step.dig('navigationInstruction', 'instructions').to_s.squish,
          'maneuver' => step.dig('navigationInstruction', 'maneuver').to_s }
      end
      [steps, Array(route['warnings']).map(&:to_s), decode(route.dig('polyline', 'encodedPolyline').to_s)]
    rescue StandardError => e
      Rails.logger.warn("[RottaHub::RouteInsights] google: #{e.class} #{e.message.first(80)}")
      [[], [], []]
    end

    def google_facts(steps, google_warnings)
      facts = []
      ferry = steps.find { |step| step['maneuver'].start_with?('FERRY') || step['text'].match?(FERRY) }
      if ferry
        crossing = ferry['text'].split(/(?<=[.!])\s+|\s+(?=Estrada com ped)/).first.to_s
        crossing = crossing.sub(/\APegue (o|a) (barco|balsa)\s*/i, '').gsub(/\s*Estrada com ped[aá]gio\.?/i, '').strip
        detail = crossing.present? ? "Travessia: #{crossing}. " : ''
        facts << warning('ferry', 'alert', 'rota', 'A rota tem travessia de balsa',
                         "#{detail}Confira horários, fila e se a balsa leva o tamanho do caminhão.", 'Google Maps')
      end
      google_warnings.reject do |text|
        text.match?(/ped[aá]gio|toll/i) || (ferry && text.match?(FERRY))
      end.first(2).each do |text|
        facts << if text.match?(/restri[cç](ão|ões|oes) de placa/i)
                   warning('truck_restriction', 'attention', 'rota', 'Rodízio de placas no trajeto',
                           "#{text} Confira o final da placa do caminhão para o dia da mudança.", 'Google Maps')
                 else
                   warning('other', 'info', 'rota', 'Aviso do Google Maps', text, 'Google Maps')
                 end
      end
      facts
    end

    # ---------- OpenStreetMap ----------

    def osm_facts(polyline)
      along = osm_along_route(polyline)
      ends = [[:coleta, polyline.first], [:entrega, polyline.last]].flat_map { |place, point| osm_endpoint(place, point) }
      along + ends
    rescue StandardError => e
      Rails.logger.warn("[RottaHub::RouteInsights] osm: #{e.class} #{e.message.first(80)}")
      []
    end

    def osm_along_route(polyline)
      line = query_line(polyline).map { |lat, lng| format('%.6f,%.6f', lat, lng) }.join(',')
      query = <<~QL
        [out:json][timeout:25];
        way(around:60,#{line})[highway]->.near;
        (
          way.near[surface~"^(#{UNPAVED})$"];
          way.near[hgv~"^(no|destination|delivery)$"];
          way.near[maxweight];
          way.near[maxheight];
          way.near[maxlength];
        );
        out tags geom;
      QL
      ways = overpass(query)
      return [] if ways.empty?

      index = SegmentIndex.new(polyline)
      on_route = ways.filter_map do |way|
        meters, position = index.length_along(Array(way['geometry']).map { |node| [node['lat'], node['lon']] })
        { tags: way['tags'] || {}, meters: meters, position: position } if meters.positive?
      end
      unpaved_warning(on_route, index) + restriction_warnings(on_route, index)
    end

    def unpaved_warning(on_route, index)
      stretch = on_route.select { |way| way[:tags]['surface'].to_s.match?(/^(#{UNPAVED})$/) }
      total = stretch.sum { |way| way[:meters] }
      return [] if total < MIN_UNPAVED_METERS

      place = index.place_of(stretch.max_by { |way| way[:meters] }[:position])
      km = total >= 1000 ? "#{(total / 1000.0).round(1).to_s.tr('.', ',')} km" : "#{total.round(-1)} m"
      names = stretch.filter_map { |way| way[:tags]['name'] }.uniq.first(2)
      detail = "Cerca de #{km} sem asfalto#{names.any? ? " (#{names.join(', ')})" : ''}. " \
               'Com chuva o caminhão pode atolar; confirme o acesso com o cliente.'
      [warning('unpaved', 'attention', place, 'Trecho de estrada de chão', detail, 'OpenStreetMap')]
    end

    def restriction_warnings(on_route, index)
      out = []
      hgv = on_route.select { |way| way[:tags]['hgv'].to_s.match?(/^(no|destination|delivery)$/) && way[:meters] >= MIN_RESTRICTED_METERS }
      if hgv.any?
        names = hgv.filter_map { |way| way[:tags]['name'] }.uniq.first(3)
        only_access = hgv.all? { |way| way[:tags]['hgv'] != 'no' }
        title = only_access ? 'Caminhão só para carga e descarga' : 'Trecho proibido para caminhão'
        detail = "#{names.any? ? names.join(', ') : 'Rua no trajeto'}: placa de restrição a caminhões no mapa. " \
                 'Confirme a entrada do veículo ou combine um caminho alternativo.'
        out << warning('truck_restriction', only_access ? 'attention' : 'alert', index.place_of(hgv.first[:position]),
                       title, detail, 'OpenStreetMap')
      end
      # Only limits a moving truck can hit (a 45 t limit is not news).
      { 'maxheight' => ['Altura máxima no trajeto', 'm de altura', 4.6],
        'maxweight' => ['Peso máximo no trajeto', 't de peso', 23],
        'maxlength' => ['Comprimento máximo no trajeto', 'm de comprimento', 16] }.each do |tag, (title, unit, ceiling)|
        limited = on_route.select do |way|
          limit = number(way[:tags][tag])
          way[:meters] >= MIN_RESTRICTED_METERS && limit && limit <= ceiling
        end
        next if limited.empty?

        tightest = limited.min_by { |way| number(way[:tags][tag]) }
        value = number(tightest[:tags][tag]).to_s.sub(/\.0$/, '').tr('.', ',')
        where = tightest[:tags]['name'].presence || 'um trecho da rota'
        out << warning('truck_restriction', 'attention', index.place_of(tightest[:position]),
                       "#{title}: #{value} #{unit.split.first}",
                       "Limite de #{value} #{unit} em #{where}. Confira se o caminhão escolhido passa.", 'OpenStreetMap')
      end
      out
    end

    def osm_endpoint(place, point)
      lat, lng = point
      ways = overpass(<<~QL, timeout: 15)
        [out:json][timeout:15];
        way(around:#{END_RADIUS},#{format('%.6f,%.6f', lat, lng)})[highway][highway!~"^(footway|path|cycleway|steps|pedestrian|track|bus_stop|platform|corridor)$"];
        out tags geom;
      QL
      street = ways.min_by { |way| SegmentIndex.distance_to_way([lat, lng], Array(way['geometry']).map { |n| [n['lat'], n['lon']] }) }
      return [] unless street

      tags = street['tags'] || {}
      label = place == :coleta ? 'coleta' : 'entrega'
      name = tags['name'].presence || 'a rua'
      out = []
      if MAIN_ROADS.include?(tags['highway'])
        out << warning('main_street', 'attention', label, "Endereço de #{label} em #{ROAD_NAMES[tags['highway']]}",
                       "#{name} é #{ROAD_NAMES[tags['highway']]} no mapa: trânsito intenso para parar o caminhão. " \
                       'Combine horário e vaga antes.', 'OpenStreetMap')
      end
      if no_parking?(tags)
        out << warning('parking', 'attention', label, "Proibido estacionar na rua da #{label}",
                       "#{name} está marcada sem estacionamento no mapa. Peça autorização de carga e descarga " \
                       'ou combine onde o caminhão vai parar.', 'OpenStreetMap')
      end
      if bus_lane?(tags)
        out << warning('parking', 'attention', label, "Faixa de ônibus na rua da #{label}",
                       "#{name} tem faixa exclusiva de ônibus no mapa: parar nela pode gerar multa.", 'OpenStreetMap')
      end
      out
    rescue StandardError => e
      Rails.logger.warn("[RottaHub::RouteInsights] osm end: #{e.class} #{e.message.first(80)}")
      []
    end

    def no_parking?(tags)
      tags.any? do |key, value|
        key.start_with?('parking:') && !key.include?('condition:time') &&
          value.to_s.match?(/\A(no|no_parking|no_stopping|no_standing|fire_lane)\z/) &&
          key.match?(/\Aparking:(lane:)?(both|left|right)(:restriction|:condition)?\z|\Aparking:(both|left|right)\z/)
      end
    end

    def bus_lane?(tags)
      tags['busway'].present? || tags.any? { |key, value| key.start_with?('lanes:bus') || (key.start_with?('busway') && value != 'no') }
    end

    def number(value)
      match = value.to_s.tr(',', '.')[/\d+(\.\d+)?/]
      match && match.to_f.positive? ? match.to_f : nil
    end

    def overpass(query, timeout: 30)
      OVERPASS_ENDPOINTS.each do |endpoint|
        host = URI(endpoint).host
        response = if query.bytesize > 6000
                     HTTParty.post(endpoint, body: URI.encode_www_form(data: query),
                                             headers: overpass_headers.merge('Content-Type' => 'application/x-www-form-urlencoded'),
                                             timeout: timeout)
                   else
                     HTTParty.get(endpoint, query: { data: query }, headers: overpass_headers, timeout: timeout)
                   end
        payload = response.parsed_response
        payload = JSON.parse(payload.to_s.sub(/\A\xEF\xBB\xBF/, '').strip) if payload.is_a?(String)
        if response.code.to_i == 200 && payload.is_a?(Hash) && payload.key?('elements')
          @osm_status = 'ok'
          return Array(payload['elements']).select { |element| element['type'] == 'way' }
        end

        osm_note("#{host} HTTP #{response.code} #{response.headers['content-type']} #{payload.class} #{response.body.to_s[0, 60].inspect}")
      rescue StandardError => e
        osm_note("#{host} #{e.class}")
      end
      @osm_status ||= 'unavailable'
      []
    end

    def overpass_headers
      { 'User-Agent' => USER_AGENT, 'Accept' => '*/*' }
    end

    def osm_note(text)
      Rails.logger.warn("[RottaHub::RouteInsights] overpass #{text}")
      (@osm_notes ||= []) << text
    end

    # Dense near the two addresses (where a dirt road or a restriction matters
    # most), sparser in the middle; the exact check is done on the full line.
    def query_line(points)
      total = 0.0
      cumulative = [0.0]
      points.each_cons(2) { |a, b| cumulative << (total += SegmentIndex.meters(a, b)) }
      core = CORE_KM * 1000
      picked = []
      last_kept = -Float::INFINITY
      points.each_with_index do |point, i|
        at = cumulative[i]
        near_end = at <= core || at >= total - core
        next unless near_end || at - last_kept >= MIDDLE_STEP_METERS || i == points.size - 1

        picked << point
        last_kept = at
      end
      picked.size > MAX_QUERY_POINTS ? picked.each_slice((picked.size.to_f / MAX_QUERY_POINTS).ceil).map(&:first) : picked
    end

    def decode(encoded)
      points = []
      index = lat = lng = 0
      while index < encoded.length
        [0, 1].each do |axis|
          result = shift = 0
          loop do
            byte = encoded[index].ord - 63
            index += 1
            result |= (byte & 0x1f) << shift
            shift += 5
            break if byte < 0x20
          end
          delta = result.odd? ? ~(result >> 1) : (result >> 1)
          if axis.zero?
            lat += delta
          else
            lng += delta
          end
        end
        points << [lat / 1e5, lng / 1e5]
      end
      points
    end

    def warning(kind, level, place, title, detail, source)
      { 'kind' => kind, 'level' => level, 'place' => place.to_s, 'title' => title, 'detail' => detail,
        'certainty' => 'confirmado', 'source' => source }
    end

    # The route as segments in a coarse grid, to measure how much of an OSM
    # way runs along it (both ends of a piece within ON_ROUTE_METERS).
    class SegmentIndex
      CELL = 0.002

      def self.meters(a, b)
        lat = (a[0] + b[0]) / 2 * Math::PI / 180
        dx = (b[1] - a[1]) * 111_320 * Math.cos(lat)
        dy = (b[0] - a[0]) * 110_540
        Math.sqrt(dx * dx + dy * dy)
      end

      def self.point_segment(p, a, b)
        lat = p[0] * Math::PI / 180
        ax = (a[1] - p[1]) * 111_320 * Math.cos(lat)
        ay = (a[0] - p[0]) * 110_540
        bx = (b[1] - p[1]) * 111_320 * Math.cos(lat)
        by = (b[0] - p[0]) * 110_540
        dx = bx - ax
        dy = by - ay
        len = dx * dx + dy * dy
        t = len.zero? ? 0 : [[-(ax * dx + ay * dy) / len, 0].max, 1].min
        Math.sqrt((ax + t * dx)**2 + (ay + t * dy)**2)
      end

      def self.distance_to_way(point, nodes)
        return Float::INFINITY if nodes.empty?
        return meters(point, nodes.first) if nodes.size == 1

        nodes.each_cons(2).map { |a, b| point_segment(point, a, b) }.min
      end

      def initialize(points)
        @points = points
        @grid = Hash.new { |hash, key| hash[key] = [] }
        points.each_cons(2).with_index do |(a, b), i|
          cells_for(a, b).each { |cell| @grid[cell] << i }
        end
      end

      # [meters of the way that run along the route, route index of the first]
      def length_along(nodes)
        meters = 0.0
        first = nil
        nodes.each_cons(2) do |a, b|
          ia = nearest(a)
          ib = nearest(b)
          next unless ia && ib

          meters += self.class.meters(a, b)
          first ||= ia
        end
        [meters, first]
      end

      def place_of(position)
        return 'rota' unless position

        share = position.to_f / [@points.size - 1, 1].max
        if share <= 0.15 then 'coleta'
        elsif share >= 0.85 then 'entrega'
        else 'rota'
        end
      end

      private

      def nearest(point)
        key = cell(point)
        candidates = [-1, 0, 1].product([-1, 0, 1]).flat_map { |dy, dx| @grid[[key[0] + dy, key[1] + dx]] }.uniq
        best = candidates.min_by { |i| self.class.point_segment(point, @points[i], @points[i + 1]) }
        best if best && self.class.point_segment(point, @points[best], @points[best + 1]) <= ON_ROUTE_METERS
      end

      def cell(point)
        [(point[0] / CELL).floor, (point[1] / CELL).floor]
      end

      def cells_for(a, b)
        steps = [(self.class.meters(a, b) / 150).ceil, 1].max
        (0..steps).map do |s|
          t = s.to_f / steps
          cell([a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t])
        end.uniq
      end
    end
  end
end
