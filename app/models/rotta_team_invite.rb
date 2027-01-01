class RottaTeamInvite < ApplicationRecord
  OPEN = %w[sent code asked].freeze
  STATUSES = (OPEN + %w[approved refused canceled]).freeze

  belongs_to :account

  validates :status, inclusion: { in: STATUSES }
  scope :open, -> { where(status: OPEN) }

  def expired?
    %w[sent code].include?(status) && expires_at.past?
  end
end
