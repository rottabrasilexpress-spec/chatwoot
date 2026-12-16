require 'json'

# Smart warnings for a move route, shown under the map in the chat.
# Facts Google states on the route (ferry crossings, unpaved stretches, its own
# warnings) are "confirmado". The AI then reads the two addresses and the
# streets of the route and adds what it knows about them (busy main street,
# no-parking street, truck restrictions in the city), always as "conferir":
# nothing it says is presented as certain. Tolls are never mentioned.
module RottaHub
  class RouteInsights
    ENDPOINT = 'https://routes.googleapis.com/directions/v2:computeRoutes'.freeze
    FIELDS = %w[
      routes.warnings
      routes.legs.steps.distanceMeters
      routes.legs.steps.navigationInstruction
    ].join(',').freeze
    FERRY = /\b(balsa|ferry|travessia|barca)\b/i
    UNPAVED = /(não pavimentad|nao pavimentad|estrada de terra|estrada de chão|unpaved|sem pavimenta)/i
    KINDS = %w[ferry unpaved parking main_street truck_restriction access other].freeze
    LEVELS = %w[alert attention info].freeze
    PLACES = %w[coleta entrega rota].freeze
    MAX_STEPS = 18

    def initialize(origin:, destination:)
      @origin = origin
      @destination = destination
    end

    def call
      steps, google_warnings = route_steps
      facts = confirmed_facts(steps, google_warnings)
      ai = ai_warnings(steps, facts)
      { 'warnings' => (facts + ai).first(8) }
    end

    private

    def route_steps
      api_key = ENV['GOOGLE_ROUTES_API_KEY'].presence
      return [[], []] if api_key.blank?

      response = HTTParty.post(
        ENDPOINT,
        query: { key: api_key },
        headers: { 'Content-Type' => 'application/json', 'X-Goog-FieldMask' => FIELDS },
        body: {
          origin: { address: @origin },
          destination: { address: @destination },
          travelMode: 'DRIVE',
          languageCode: 'pt-BR',
          units: 'METRIC'
        }.to_json,
        timeout: 15
      )
      route = response.parsed_response.is_a?(Hash) ? response.parsed_response.dig('routes', 0) : nil
      return [[], []] unless response.success? && route

      steps = Array(route['legs']).flat_map { |leg| Array(leg['steps']) }.map do |step|
        {
          'text' => step.dig('navigationInstruction', 'instructions').to_s.squish,
          'maneuver' => step.dig('navigationInstruction', 'maneuver').to_s,
          'km' => (step['distanceMeters'].to_f / 1000).round(1)
        }
      end
      [steps, Array(route['warnings']).map(&:to_s)]
    rescue StandardError => e
      Rails.logger.warn("[RottaHub::RouteInsights] route: #{e.class} #{e.message.first(80)}")
      [[], []]
    end

    def confirmed_facts(steps, google_warnings)
      facts = []
      ferry = steps.find { |step| step['maneuver'].start_with?('FERRY') || step['text'].match?(FERRY) }
      if ferry
        facts << warning('ferry', 'alert', 'rota', 'A rota tem travessia de balsa',
                         "#{ferry['text'].presence || 'Travessia de balsa no caminho'}. Confira horários, " \
                         'fila e se a balsa aceita o tamanho do caminhão.', 'confirmado')
      end
      unpaved = google_warnings.find { |text| text.match?(UNPAVED) }
      if unpaved
        facts << warning('unpaved', 'attention', 'rota', 'Trecho de estrada de chão',
                         "#{unpaved} Em dia de chuva o caminhão pode atolar.", 'confirmado')
      end
      google_warnings.reject { |text| text == unpaved || text.match?(/ped[aá]gio|toll/i) }.first(2).each do |text|
        facts << warning('other', 'info', 'rota', 'Aviso do Google Maps', text, 'confirmado')
      end
      facts
    end

    def ai_warnings(steps, facts)
      api_key = GlobalAiAssistant::ProviderConfig.api_key
      return [] if api_key.blank?

      client = GlobalAiAssistant::OpenRouterClient.new(
        api_key: api_key, api_base: GlobalAiAssistant::ProviderConfig.api_base,
        timeout: 25, reasoning: { enabled: false }, max_tokens: 900
      )
      content = client.call([
                              { role: 'system', content: prompt },
                              { role: 'user', content: JSON.generate(context(steps, facts)) }
                            ])
      parse(content)
    rescue StandardError => e
      Rails.logger.warn("[RottaHub::RouteInsights] ai: #{e.class} #{e.message.first(80)}")
      []
    end

    def context(steps, facts)
      picked = steps.size > MAX_STEPS ? steps.first(MAX_STEPS / 2) + steps.last(MAX_STEPS / 2) : steps
      {
        endereco_coleta: @origin,
        endereco_entrega: @destination,
        ruas_da_rota: picked.map { |step| step['text'] }.reject(&:blank?),
        avisos_ja_confirmados: facts.map { |fact| fact['title'] }
      }
    end

    def prompt
      <<~PROMPT
        Você ajuda a equipe da Rotta Brasil Express, empresa de mudanças com caminhão, a se preparar para uma rota.
        Recebe o endereço de coleta, o de entrega e as instruções de navegação do Google. Devolva avisos úteis para o
        motorista e para o atendente, em português do Brasil, frases curtas e práticas.

        Avalie somente isto:
        - main_street: a rua da coleta ou da entrega é avenida movimentada, corredor de ônibus ou via de trânsito rápido.
        - parking: rua onde é comum ser proibido estacionar ou parar caminhão (corredor de ônibus, faixa azul, ciclofaixa,
          centro comercial), sugerindo pedir autorização ou usar carga e descarga.
        - truck_restriction: restrição de circulação de caminhão na cidade (por exemplo a Zona de Máxima Restrição de
          Circulação em São Paulo, restrições de horário no centro de Rio de Janeiro, Belo Horizonte, Curitiba, Porto
          Alegre e outras), dizendo quando só VUC entra ou em quais horários.
        - access: rua estreita, ladeira forte, condomínio com regra de mudança, área de difícil manobra.
        - unpaved e ferry: só se o endereço deixar claro (zona rural, ilha, sítio), porque o Google já informou o resto.

        Regras:
        - Nunca invente. Se não tiver motivo concreto para um aviso, não escreva.
        - Nunca fale de pedágio, preço ou prazo.
        - Não repita os avisos_ja_confirmados.
        - No máximo 5 avisos. Se não houver nada relevante, devolva lista vazia.
        - place é "coleta", "entrega" ou "rota". level é "alert" (pode impedir a mudança), "attention" (exige preparo)
          ou "info".

        Responda SOMENTE com JSON: {"warnings":[{"kind":"","level":"","place":"","title":"","detail":""}]}
      PROMPT
    end

    def parse(content)
      text = content.to_s[/\{.*\}/m]
      return [] unless text

      Array(JSON.parse(text)['warnings']).filter_map do |item|
        next unless item.is_a?(Hash)

        title = item['title'].to_s.squish.first(90)
        detail = item['detail'].to_s.squish.first(260)
        next if title.blank? || "#{title} #{detail}".match?(/ped[aá]gio/i)

        warning(item['kind'], item['level'], item['place'], title, detail, 'conferir')
      end.first(5)
    rescue JSON::ParserError
      []
    end

    def warning(kind, level, place, title, detail, certainty)
      {
        'kind' => KINDS.include?(kind) ? kind : 'other',
        'level' => LEVELS.include?(level) ? level : 'info',
        'place' => PLACES.include?(place) ? place : 'rota',
        'title' => title,
        'detail' => detail,
        'certainty' => certainty
      }
    end
  end
end
