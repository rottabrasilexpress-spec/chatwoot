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

    step('perfil') { copy_profile(link) }
    step('orcamento') { quote('levar') }
    step('etiqueta') { move_stage }
  end

  # `link`: the mark as it was before it was taken off.
  def back!(link)
    step('perfil') { clear_profile }
    step('orcamento') { quote('desfazer') }
    step('etiqueta') { return_stage(link['trail'].to_h) }
  end

  private

  # One that fails never holds the others, nor the answer to the client.
  def step(name)
    yield
  rescue StandardError => e
    Rails.logger.error("[rotta] vinculo: levar #{name} contact=#{@came.id} #{e.class} #{e.message.first(160)}")
  end

  def quote(action)
    from, to = [@quoted, @came].map { |contact| contact.phone_number.to_s.gsub(/\D/, '') }
    return if [from, to].any? { |digits| digits.length < 12 }

    response = self.class.n8n(action, de: from, para: to)
    raise "n8n HTTP #{response.status}" unless response.success?
  end

  # ---------- profile

  def copy_profile(link)
    fields = TRUSTED.include?(link['source']) ? FIELDS + ADDRESSES : FIELDS
    theirs = Rotta::TypedProfile.hash_at(@quoted.reload.custom_attributes.to_h, PROFILE).slice(*fields).compact_blank
    write_profile { |mine| theirs.reject { |field, _| mine[field].present? }.then { |missing| mine.merge(missing) if missing.any? } }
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
    return if theirs.nil? || mine.nil? || [theirs, mine].any? { |conversation| slugs(conversation).intersect?(HELD) }

    return if slugs(theirs).include?('kelvin')

    stages = theirs.label_list.select { |label| stage?(label) }
    # Put away: she stays there, and the move goes on with the other person.
    known = theirs.rotta_archived? ? Array(theirs.additional_attributes.to_h['rotta_archived_previous_labels']) : stages
    stage = [STAGE, FIRST_STAGES.second].find { |slug| known.any? { |label| quoted?(label) == (slug == STAGE) && stage?(label) } }
    return if stage.nil?

    added = title(stage) unless further?(mine, stage)
    change(mine) { |labels| labels.reject { |label| ARCHIVED.include?(LL.stage_of(label)) || (added && stage?(label)) } + [added].compact }
    change(theirs) { |labels| labels - stages }
    LL::Store.annotate!(@came, @quoted, 'trail' => { 'from' => stages, 'to' => added }.compact)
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
