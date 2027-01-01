# "Relatar problema": anybody of the team tells what went wrong, a doubt or an
# idea, with photos and videos. Each person follows their own; the master sees
# everybody's, is told when one arrives and is the one who answers. See
# Rotta::Reports::Store and Rotta::Team.
class Api::V1::Accounts::RottaReportsController < Api::V1::Accounts::BaseController
  KINDS = %w[problem doubt idea].freeze
  STATUSES = %w[new looking approval fixed guided later closed].freeze
  MAX_FILES = 10
  MAX_BYTES = 50.megabytes
  FILE_TYPE = %r{\A(?:(?:image|video)/[\w.+-]+|application/pdf)\z}
  CONTEXT = %w[page conversation_id browser screen version theme sidebar online].freeze
  ANSWERED_EVENT = 'rotta_report.answered'.freeze
  CREATED_EVENT = 'rotta_report.created'.freeze

  rescue_from Rotta::Reports::Store::Error, with: :unavailable

  def index
    everyone = master? && ActiveModel::Type::Boolean.new.cast(params[:everyone])
    render json: { reports: present(store.list(Current.account.id, user_id: everyone ? nil : current_user.id)), can_see_all: master? }
  end

  def unseen
    render json: { count: store.unseen_answers(Current.account.id, current_user.id) }.merge(waiting_for_master)
  end

  def seen
    store.see_answers(Current.account.id, current_user.id)
    head :no_content
  end

  # A link for the browser to send one file straight to Supabase.
  def upload
    type = params[:type].to_s.split(';').first.to_s.downcase
    return refuse('Envie foto, vídeo ou PDF.') unless type.match?(FILE_TYPE)
    return refuse('O arquivo passa de 50 MB. Grave um vídeo mais curto.') if params[:size].to_i > MAX_BYTES

    path = "#{own_folder}#{SecureRandom.uuid}#{File.extname(params[:name].to_s).downcase[/\A\.[a-z0-9]{1,5}\z/]}"
    render json: { path: path, url: store.upload_link(path) }
  end

  def create
    message = params[:message].to_s.strip
    return refuse('Escreva o que aconteceu.') if message.blank?

    report = store.create(
      account_id: Current.account.id, user_id: current_user.id, user_name: current_user.name.to_s,
      kind: KINDS.include?(params[:kind]) ? params[:kind] : KINDS.first, message: message, context: context, files: files
    )
    tell_master(report)
    render json: { report: present([report]).first }, status: :created
  end

  # status, verdict (only for whoever solves it) and answer (for who reported).
  def update
    return refuse('Só o master responde os relatos.', :forbidden) unless master?

    report = store.find(Current.account.id, params[:id])
    return refuse('Relato não encontrado.', :not_found) if report.nil?

    saved = store.update(report['id'], changes_for(report))
    tell_author(saved) if saved['answer'].present? && saved['answer'] != report['answer']
    render json: { report: present([saved]).first }
  end

  private

  def store
    @store ||= Rotta::Reports::Store.new
  end

  def master?
    Rotta::Team.master?(Current.account_user)
  end

  def own_folder
    "#{Current.account.id}/#{current_user.id}/"
  end

  # Only what this person has just sent.
  def files
    Array(params[:files]).first(MAX_FILES).filter_map do |file|
      path = file[:path].to_s
      next unless path.start_with?(own_folder) && path.exclude?('..')

      { path: path, name: file[:name].to_s.squish.first(120), type: file[:type].to_s.first(60), size: file[:size].to_i }
    end
  end

  # Where the person was and what failed on the screen: whoever investigates
  # does not have to ask.
  def context
    given = params[:context].respond_to?(:to_unsafe_h) ? params[:context].to_unsafe_h : {}
    given.slice(*CONTEXT).transform_values { |value| value.to_s.first(300) }
         .merge('errors' => Array(given['errors']).first(12).map { |line| line.to_s.first(300) })
  end

  def changes_for(report)
    fields = params.permit(:status, :verdict, :answer).to_h.compact
    fields.delete('status') unless STATUSES.include?(fields['status'])
    fields.merge!('answered_at' => Time.current.iso8601, 'answer_seen_at' => nil) if fields['answer'].present? && fields['answer'] != report['answer']
    fields
  end

  # The report is already saved: a notice that fails does not undo it.
  def tell_master(report)
    master = Rotta::Team.master_of(Current.account)
    return if master.nil? || master.id == current_user.id

    notice = { account_id: Current.account.id, id: report['id'], number: report['number'], kind: report['kind'],
               by: current_user.available_name, message: report['message'].to_s.squish.first(160) }
    ActionCableBroadcastJob.perform_later([master.pubsub_token], CREATED_EVENT, notice)
    Rotta::PhonePushJob.perform_later('report', notice.stringify_keys)
  rescue StandardError => e
    Rails.logger.warn("[Rotta::Reports] aviso ao master #{e.class}")
  end

  # How many of the others nobody has looked at yet.
  def waiting_for_master
    return {} unless master?

    { waiting: store.waiting(Current.account.id, current_user.id) }
  end

  def tell_author(report)
    author = Current.account.users.find_by(id: report['user_id'])
    return unless author

    ActionCableBroadcastJob.perform_later([author.pubsub_token], ANSWERED_EVENT,
                                          { account_id: Current.account.id, number: report['number'], status: report['status'], answer: report['answer'] })
  end

  # The internal notes only go to who can answer.
  def present(reports)
    links = store.links(reports.flat_map { |report| Array(report['files']).pluck('path') })
    reports.map do |report|
      shown = report.merge('files' => Array(report['files']).map { |file| file.merge('url' => links[file['path']]) })
      master? ? shown : shown.except('verdict', 'context')
    end
  end

  def unavailable(error)
    refuse(error.message, :failed_dependency)
  end

  def refuse(message, status = :unprocessable_entity)
    render json: { error: message }, status: status
  end
end
