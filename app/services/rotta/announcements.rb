# "Comunicados": the master writes to the manager and the agents, the manager
# only to the agents. Each one confirms the reading, and only who wrote (and the
# master) sees who did. An account without a role is never told.
class Rotta::Announcements
  class Error < StandardError; end

  EVENT = 'rotta_announcement.created'.freeze
  SHOWN = 20
  PENDING = 5
  UUID = /\A\h{8}-\h{4}-\h{4}-\h{4}-\h{12}\z/

  def initialize(account, membership)
    @account = account
    @membership = membership
  end

  # Who this person may write to.
  def audience
    allowed = { master: %i[manager agent], manager: %i[agent] }[role] || []
    members.select { |member| allowed.include?(Rotta::Team.role(member)) && member.user_id != @membership.user_id }.map(&:user)
  end

  def sent
    scope = RottaAnnouncement.where(account_id: @account.id)
    scope = scope.where(author_id: @membership.user_id) unless role == :master
    scope.includes(:author, receipts: :user).order(id: :desc).limit(SHOWN).map { |item| card(item).merge(mine: item.author_id == @membership.user_id, people: readers(item)) }
  end

  # to: 'everyone' or the ids of who receives it.
  def send!(request_id:, kind:, title:, body:, to:)
    raise Error, 'Recarregue a página e tente de novo.' unless request_id.to_s.match?(UUID)

    people = chosen(to)
    raise Error, 'Escolha quem vai receber.' if people.empty?

    item = RottaAnnouncement.new(account_id: @account.id, author_id: @membership.user_id, kind: kind.to_s, title: title.to_s.squish,
                                 body: body.to_s.strip, request_id: request_id)
    raise Error, problem(item) unless item.valid?

    RottaAnnouncement.transaction(requires_new: true) do
      item.save!
      people.each { |user| item.receipts.create!(user: user) }
    end
    tell(item, people)
    item
  rescue ActiveRecord::RecordNotUnique
    RottaAnnouncement.find_by!(account_id: @account.id, request_id: request_id)
  end

  # What this person has not confirmed yet, the oldest first.
  def pending
    rows = RottaAnnouncementReceipt.where(user_id: @membership.user_id, read_at: nil).joins(:announcement)
                                   .where(rotta_announcements: { account_id: @account.id }).includes(announcement: :author)
    rows.order(:id).limit(PENDING).map { |row| card(row.announcement) }
  end

  def read!(id)
    RottaAnnouncementReceipt.joins(:announcement).where(rotta_announcements: { account_id: @account.id })
                            .where(announcement_id: id, user_id: @membership.user_id, read_at: nil).find_each { |row| row.update!(read_at: Time.current) }
  end

  private

  def role
    @role ||= Rotta::Team.role(@membership)
  end

  def members
    @members ||= @account.account_users.includes(:user).to_a
  end

  def chosen(to)
    return audience if to == 'everyone'

    ids = Array(to).map(&:to_i).uniq
    people = audience.select { |user| ids.include?(user.id) }
    raise Error, 'Você não pode escrever para uma das pessoas escolhidas.' if people.size != ids.size

    people
  end

  def problem(item)
    return 'Escreva o assunto e a mensagem.' if item.title.blank? || item.body.blank?
    return 'Escolha o tipo do comunicado.' unless RottaAnnouncement::KINDS.include?(item.kind)

    'O assunto vai até 80 letras e a mensagem até 1.500.'
  end

  def card(item)
    author = item.author
    { id: item.id, kind: item.kind, title: item.title, body: item.body, sent_at: item.created_at.iso8601,
      author: author && { name: author.available_name, photo: author.avatar_url.presence, role: role_of(author.id) } }
  end

  def role_of(user_id)
    Rotta::Team.role(members.find { |member| member.user_id == user_id })
  end

  def readers(item)
    item.receipts.sort_by(&:id).map { |row| { id: row.user_id, name: row.user.available_name, read_at: row.read_at&.iso8601 } }
  end

  # It is already saved: a notice that fails does not undo it.
  def tell(item, people)
    ActionCableBroadcastJob.perform_later(people.map(&:pubsub_token), EVENT, { account_id: @account.id, id: item.id })
    Rotta::PhonePushJob.perform_later('announcement', item.id)
  rescue StandardError => e
    Rails.logger.warn("[Rotta::Announcements] aviso #{e.class}")
  end
end
