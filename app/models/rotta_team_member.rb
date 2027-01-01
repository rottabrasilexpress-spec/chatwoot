class RottaTeamMember < ApplicationRecord
  ZONE = 'America/Sao_Paulo'.freeze

  belongs_to :account
  belongs_to :user

  validates :status, inclusion: { in: %w[active left] }
  scope :active, -> { where(status: 'active') }

  def allowed
    Rotta::Team::Access.allowed(permissions)
  end

  # Why this person is out right now, in words they can read; nil when they are in.
  def blocked
    return 'O seu acesso foi encerrado. Fale com a equipe.' unless status == 'active'
    return 'O seu acesso está em pausa. Fale com a equipe.' if paused_at

    'Agora está fora do seu horário de trabalho.' if hours.present? && !within_hours?
  end

  def within_hours?(now = Time.current.in_time_zone(ZONE))
    clock = now.strftime('%H:%M')
    Array(hours['days']).include?(now.wday) && clock >= hours['from'].to_s && clock < hours['to'].to_s
  end
end
