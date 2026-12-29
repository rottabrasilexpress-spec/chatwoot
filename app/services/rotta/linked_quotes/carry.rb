# The move goes along with who continues it: the quote we sent (so the assistant
# and the calculator know the price and the list, and a change is a
# recalculation, not a new client), the empty fields of the profile and the stage
# of the follow-up. Nothing leaves whoever asked for the quote except the stage:
# one move has one follow-up. "Desfazer" puts everything back.
class Rotta::LinkedQuotes::Carry
  LL = Rotta::LinkedQuotes
  URL = 'https://saas.via-cargo.com/webhook/rotta-chatwoot-vinculo-v1'.freeze
  PROFILE = Rotta::TypedProfile::PROFILE_KEY
  FIELDS = %w[origin destination move_date budget_value items helpers_origin helpers_destination assembly_items disassembly_items].freeze
  ADDRESSES = %w[origin_address destination_address].freeze
  # Told by whoever asked for the quote, or by the team: the addresses may go.
  TRUSTED = %w[passou_numero equipe].freeze
  FIRST_STAGES = %w[contato-instantaneo primeiro-contato segundo-contato terceiro-contato ultimo-contato].freeze
  # Closed, or with a queue of its own: nobody's stage changes by itself. With
  # KELVIN the value is on its way, and the stage goes along with it (Handoff).
  HELD = [*LL::CLOSED_STAGES, LL::FINISHED_STAGE, 'mudanca-futura'].freeze
  ARCHIVED = %w[arquivado arquivados].freeze
  STAGE = 'orcamento-feito'.freeze

  def self.n8n(action, **payload)
    RottaFollowUp::AdminClient.post(URL, payload.merge(acao: action))
  end

  def initialize(quoted, came)
    @quoted = quoted
    @came = came
  end

  def call
    link = LL::Store.link(@came.reload, @quoted.id)
    return unless link && link['state'] == LL::CONFIRMED && link['role'] == LL::QUOTED

    road = LL::Progress.new(@quoted, @came)
    road.start!
    road.run('orcamento') { take_quote }
    road.run('perfil') { copy_profile(link) }
    road.run('etiqueta') { move_stage }
    road.run('caio') { watch }
    road.run('leitura') { read_both }
  end

  # `link`: the mark as it was before it was taken off.
  def back!(link)
    step('perfil') { clear_profile }
    step('orcamento') { quote('desfazer') }
    step('etiqueta') { return_stage(link['trail'].to_h) }
    step('caio') { stop_watching }
  end

  private

  # One that fails never holds the others.
  def step(name)
    yield
  rescue StandardError => e
    Rails.logger.error("[rotta] vinculo: voltar #{name} contact=#{@came.id} #{e.class} #{e.message.first(160)}")
  end

  # ---------- quote

  def take_quote
    done = quote('levar')
    name = LL.first_name(@came)
    return [:skipped, 'Ainda não existe orçamento com valor'] if done.nil? || done['achados'].to_i.zero?
    return [:skipped, "#{name} já tem um orçamento mais novo, e é ele que vale"] if done['levados'].to_i.zero?

    [@quoted, @came].each { |contact| forget_quotes(contact) }
    price = LL::Moves.new(@quoted, remote: false).open.first&.price
    ["O último orçamento", price && RottaHub::FreightTotal.brl(price), "agora também vale para #{name}"].compact.join(' ')
  end

  def forget_quotes(contact)
    phone = contact.phone_number.to_s.gsub(/\D/, '')
    %w[quote_history quote_cubage].each { |name| Rails.cache.delete("rotta:#{name}:#{phone}") }
  end

  def quote(action)
    from, to = [@quoted, @came].map { |contact| contact.phone_number.to_s.gsub(/\D/, '') }
    return if [from, to].any? { |digits| digits.length < 12 }

    response = self.class.n8n(action, de: from, para: to)
    raise "n8n HTTP #{response.status}" unless response.success?

    response.body
  end

  # ---------- profile

  def copy_profile(link)
    fields = TRUSTED.include?(link['source']) ? FIELDS + ADDRESSES : FIELDS
    theirs = Rotta::TypedProfile.hash_at(@quoted.reload.custom_attributes.to_h, PROFILE).slice(*fields).compact_blank
    return [:skipped, 'O perfil ainda está vazio'] if theirs.empty?

    taken = 0
    write_profile do |mine|
      missing = theirs.reject { |field, _| mine[field].present? }
      taken = missing.size
      mine.merge(missing) if missing.any?
    end
    taken.zero? ? [:skipped, 'O perfil já estava preenchido'] : "#{taken} #{taken == 1 ? 'campo levado' : 'campos levados'} para o perfil de #{LL.first_name(@came)}"
  end

  # Only what is still as it came.
  def clear_profile
    theirs = Rotta::TypedProfile.hash_at(@quoted.reload.custom_attributes.to_h, PROFILE).slice(*FIELDS, *ADDRESSES)
    write_profile do |mine|
      kept = mine.reject { |field, value| value.present? && theirs[field] == value }
      kept if kept.size != mine.size
    end
  end

  def write_profile
    @came.with_lock do
      attributes = @came.custom_attributes.to_h
      changed = yield(Rotta::TypedProfile.hash_at(attributes, PROFILE))
      @came.update!(custom_attributes: attributes.merge(PROFILE => changed)) if changed
    end
  end

  # ---------- stage of the follow-up

  def move_stage
    theirs, mine = [@quoted, @came].map { |contact| LL::Moves.new(contact, remote: false).conversation }
    return [:skipped, 'Falta uma das conversas'] if theirs.nil? || mine.nil?
    return [:skipped, 'O contrato já está em andamento: nada muda sozinho'] if [theirs, mine].any? { |talk| slugs(talk).intersect?(HELD - ['mudanca-futura']) }
    return [:skipped, 'Está em Mudança futura: continua onde está'] if [theirs, mine].any? { |talk| slugs(talk).intersect?(HELD) }
    return [:skipped, 'Está com o Kelvin: a etapa muda quando o valor sair'] if slugs(theirs).include?('kelvin')

    stages = theirs.label_list.select { |label| stage?(label) }
    # Put away: she stays there, and the move goes on with the other person.
    known = theirs.rotta_archived? ? Array(theirs.additional_attributes.to_h['rotta_archived_previous_labels']) : stages
    stage = [STAGE, FIRST_STAGES.second].find { |slug| known.any? { |label| quoted?(label) == (slug == STAGE) && stage?(label) } }
    return [:skipped, 'Nenhuma etapa para levar'] if stage.nil?

    added = title(stage) unless further?(mine, stage)
    change(mine) { |labels| labels.reject { |label| ARCHIVED.include?(LL.stage_of(label)) || (added && stage?(label)) } + [added].compact }
    change(theirs) { |labels| labels - stages }
    LL::Store.annotate!(@came, @quoted, 'trail' => { 'from' => stages, 'to' => added }.compact)
    "O acompanhamento segue só com #{LL.first_name(@came)}"
  end

  # ---------- Caio Atenção

  # Always on who goes on (Kelvin, 29/12/2026). Who is not waiting for an answer
  # gets the label without the alert: it comes with the first thing he needs.
  def watch
    talk = LL::Moves.new(@came, remote: false).conversation
    return [:skipped, 'Ainda não existe conversa'] if talk.nil?
    return [:skipped, 'O frete já está fechado'] if slugs(talk).intersect?([*LL::CLOSED_STAGES, LL::FINISHED_STAGE])

    name = LL.first_name(@came)
    return "#{name} já estava em Caio Atenção" if Rotta::PersonNeeded.label?(talk.label_list)

    title = title(Rotta::PersonNeeded::LABEL)
    return [:skipped, 'Etiqueta não encontrada'] if title.nil?

    talk.with_lock do
      talk.additional_attributes = talk.additional_attributes.to_h.merge(Rotta::PersonNeeded::KEY => reason(talk))
      talk.update_labels((talk.label_list.reject { |label| ARCHIVED.include?(LL.stage_of(label)) } + [title]).uniq)
    end
    "#{name} está em Caio Atenção para acompanhar"
  end

  def reason(talk)
    now = Time.current.iso8601
    moves = LL::Moves.new(@quoted, remote: false)
    move = moves.open.first
    detail = move ? LL::Notice.new(talk).summary(@quoted, moves, move) : "#{LL.display_name(@quoted)} fez o primeiro contato. Ainda sem orçamento."
    last = talk.messages.where(message_type: [:incoming, :outgoing], private: false).reorder(id: :desc).first
    found = { 'category' => LL::Notice::CATEGORY, 'reason' => "Continua a mudança de #{LL.display_name(@quoted)}", 'detail' => detail, 'source' => 'regra', 'applied_at' => now }
    last&.incoming? && last.created_at > 1.day.ago ? found.merge('message_id' => last.id) : found.merge('answered' => { 'at' => now, 'how' => 'vinculo' })
  end

  # Only the one a link put there.
  def stop_watching
    talk = LL::Moves.new(@came, remote: false).conversation
    return if talk.nil? || talk.additional_attributes.to_h.dig(Rotta::PersonNeeded::KEY, 'category') != LL::Notice::CATEGORY

    change(talk) { |labels| labels.reject { |label| LL.stage_of(label) == Rotta::PersonNeeded::LABEL } }
  end

  # ---------- the two conversations, read together

  def read_both
    talks = { quoted: @quoted, came: @came }.transform_values { |contact| { name: LL.first_name(contact), lines: LL::Talk.new(contact).lines(limit: 30, size: 260) } }
    return [:skipped, 'Ainda não há mensagens para ler'] if talks.values.all? { |talk| talk[:lines].empty? }

    move = LL::Moves.new(@quoted, remote: false).open.first
    about = [move&.route, move&.date_text.presence, valid_quote].compact.join(', ').presence
    brief = LL::Reader.new.brief(**talks, move: about)
    LL::Store.annotate!(@came, @quoted, 'brief' => brief.merge('at' => Time.current.iso8601))
    count = talks.values.sum { |talk| talk[:lines].size }
    "A IA leu #{count} mensagens das duas conversas"
  end

  # The newest quote that went out, whoever got it: the summary never says a
  # value is still to come when it already did.
  def valid_quote
    last = [@quoted, @came].filter_map { |contact| LL::Talk.new(contact).last_quote&.then { |quote| [quote, contact] } }.max_by { |quote, _| quote.created_at }
    return if last.nil?

    quote, contact = last
    prices = quote.content.scan(RottaHub::QuoteHistory::PRICE_LINE).map { |whole, cents| "R$ #{whole},#{cents || '00'}" }.uniq
    day = quote.created_at.in_time_zone(RottaPickup::TIME_ZONE).strftime('%d/%m')
    "orçamento que vale agora: #{prices.join(' ou ').presence || 'já enviado'}, enviado a #{LL.first_name(contact)} em #{day}"
  end

  def stage?(label)
    quoted?(label) || FIRST_STAGES.include?(LL.stage_of(label))
  end

  def quoted?(label)
    LL.stage_of(label).start_with?('orcamento-')
  end

  # Already in the same trail, or ahead of it.
  def further?(conversation, stage)
    return true if slugs(conversation).include?('kelvin') || conversation.label_list.any? { |label| quoted?(label) }

    stage != STAGE && conversation.label_list.any? { |label| stage?(label) }
  end

  def return_stage(trail)
    theirs, mine = [@quoted, @came].map { |contact| LL::Moves.new(contact, remote: false).conversation }
    change(mine) { |labels| labels - [trail['to']] } if mine && trail['to']
    return if theirs.nil? || trail['from'].blank?
    return if theirs.rotta_archived? || slugs(theirs).intersect?(HELD) || theirs.label_list.any? { |label| stage?(label) }

    change(theirs) { |labels| labels + trail['from'] }
  end

  def slugs(conversation)
    conversation.label_list.map { |label| LL.stage_of(label) }
  end

  def title(slug)
    @came.account.labels.find { |label| LL.stage_of(label.title) == slug }&.title
  end

  def change(conversation)
    conversation.with_lock do
      now = conversation.label_list.to_a
      wanted = yield(now).uniq
      conversation.update_labels(wanted) if wanted.sort != now.sort
    end
  end
end
