# The road of a link, step by step, on the two contacts: the card "Mesma
# mudança" shows each one as it happens, so nobody has to guess what went along.
# Kept in the link itself: [{ key, state, detail, at }].
class Rotta::LinkedQuotes::Progress
  LL = Rotta::LinkedQuotes
  STEPS = %w[ligar orcamento perfil etiqueta caio leitura].freeze
  CALL = 'chamada'.freeze
  MAX_DETAIL = 140

  def initialize(quoted, came)
    @quoted = quoted
    @came = came
  end

  def start!
    link = LL::Store.link(@came.reload, @quoted.id).to_h
    keys = STEPS + (link['call'] ? [CALL] : [])
    known = { 'ligar' => 'As duas conversas agora se conhecem' }
    known[CALL] = 'Já está falando com a gente, ninguém precisou chamar' if link.dig('call', 'status') == 'talking'
    save(keys.map { |key| known[key] ? step(key, 'done', known[key]) : step(key, 'waiting') })
  end

  # What the block returns: a text for a step that is done, [:skipped, text] when
  # there was nothing to take. One that fails never holds the others.
  def run(key)
    set(key, 'doing')
    state, detail = yield
    state, detail = ['done', state] unless state.is_a?(Symbol)
    set(key, state.to_s, detail)
  rescue StandardError => e
    Rails.logger.error("[rotta] vinculo: #{key} contact=#{@came.id} #{e.class} #{e.message.first(160)}")
    set(key, 'failed', 'Não consegui agora. Toque em Tentar de novo')
  end

  def set(key, state, detail = nil)
    steps = Array(LL::Store.link(@came.reload, @quoted.id).to_h['steps'])
    return if steps.none? { |item| item['key'] == key }

    save(steps.map { |item| item['key'] == key ? step(key, state, detail) : item })
  end

  private

  def step(key, state, detail = nil)
    { 'key' => key, 'state' => state, 'detail' => detail.to_s.squish.truncate(MAX_DETAIL).presence, 'at' => Time.current.iso8601 }.compact
  end

  def save(steps)
    LL::Store.annotate!(@came, @quoted, 'steps' => steps)
  end
end
