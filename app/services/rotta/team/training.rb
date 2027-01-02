# The welcome of who starts to answer customers: chapters, practice and a final
# quiz, on the screen. It opens by itself until it is finished, and a lead can ask
# for it again. Who leads only previews it, and nothing is written for them.
class Rotta::Team::Training
  Error = Rotta::Team::Invites::Error
  # The same keys of trainingLessons.js, in order.
  CHAPTERS = %w[welcome journey screen assistant person labels talk documents calendar rules safety exam].freeze
  # A chapter only who has one of these permissions goes through.
  ONLY_WITH = { 'documents' => %w[contract service_order inventory], 'calendar' => %w[calendar] }.freeze
  QUESTIONS = (1..40)
  LIMITS = { 'seconds' => 36_000, 'misses' => 500 }.freeze
  # From this many wrong answers on, the chapter is shown to who leads.
  HARD = 2

  def initialize(account, membership)
    @account = account
    @membership = membership
  end

  # nil for who does not have to do it.
  def state
    return unless agent?

    row = RottaTraining.find_by(account: @account, user_id: @membership.user_id)
    { pending: row&.finished_at.nil?, step: row&.step, done: row&.done || [], stats: row&.stats || {}, score: row&.score, total: row&.total, finished_at: row&.finished_at&.iso8601 }
  end

  def go!(step, done, stats = nil)
    fail!('A integração é de quem atende.', :forbidden) unless agent?
    fail!('Capítulo desconhecido.') unless CHAPTERS.include?(step.to_s.split(':').first) && step.to_s.length < 40
    row = record
    return state if row.finished_at

    row.update!(step: step, done: (row.done | (Array(done).map(&:to_s) & CHAPTERS)), stats: merged(row.stats, stats))
    state
  end

  def finish!(score, total)
    fail!('A integração é de quem atende.', :forbidden) unless agent?
    score = score.to_i
    total = total.to_i
    fail!('Nota inválida.') unless QUESTIONS.cover?(total) && score.between?(0, total)
    row = record
    return state if row.finished_at

    missing = required - row.done - ['exam']
    fail!('Ainda falta terminar um capítulo.') if missing.any?
    row.update!(score: score, total: total, done: required, step: 'exam', finished_at: Time.current)
    state
  end

  # What the leads see next to each person.
  def self.summary(account, user_id, can)
    row = RottaTraining.find_by(account: account, user_id: user_id)
    chapters = required_for(can)
    { started_at: row&.started_at&.iso8601, finished_at: row&.finished_at&.iso8601, done: ((row&.done || []) & chapters).size, chapters: chapters.size,
      score: row&.score, total: row&.total, minutes: (row&.stats.to_h.values.sum { |one| one['seconds'].to_i } / 60.0).ceil, hard: hard(row) }
  end

  def self.hard(row)
    row&.stats.to_h.select { |chapter, one| chapter != 'exam' && one['misses'].to_i >= HARD }.sort_by { |_, one| -one['misses'].to_i }.first(3).map(&:first)
  end

  def self.required_for(can)
    CHAPTERS.reject { |chapter| ONLY_WITH.key?(chapter) && ONLY_WITH[chapter].none? { |permission| can[permission] } }
  end

  # From the beginning, as if the person had just arrived.
  def self.again!(account, user)
    row = RottaTraining.find_or_initialize_by(account: account, user: user)
    row.update!(step: nil, done: [], score: nil, total: nil, stats: {}, started_at: nil, finished_at: nil, runs: row.persisted? ? row.runs + 1 : 1)
    ActionCable.server.broadcast(user.pubsub_token, { event: 'rotta_team.training', data: { account_id: account.id } })
  end

  private

  # Two open tabs or an old answer never take away what was already counted.
  def merged(saved, sent)
    return saved unless sent.respond_to?(:to_h)

    sent.to_h.slice(*CHAPTERS).each_with_object(saved.deep_dup) do |(chapter, one), all|
      next unless one.respond_to?(:to_h)

      all[chapter] = LIMITS.to_h { |key, most| [key, [all.dig(chapter, key).to_i, one.to_h[key].to_i.clamp(0, most)].max] }
    end
  end

  def agent?
    Rotta::Team.role(@membership) == :agent
  end

  def required
    self.class.required_for(RottaTeamMember.active.find_by!(user_id: @membership.user_id).allowed)
  end

  def record
    row = RottaTraining.create_or_find_by!(account: @account, user_id: @membership.user_id)
    row.update!(started_at: Time.current) if row.started_at.nil?
    row
  end

  def fail!(message, status = :unprocessable_entity)
    raise Error.new('training', message, status)
  end
end
