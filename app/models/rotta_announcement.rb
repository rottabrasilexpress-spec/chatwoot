class RottaAnnouncement < ApplicationRecord
  KINDS = %w[notice important praise].freeze

  belongs_to :account
  belongs_to :author, class_name: 'User', optional: true
  has_many :receipts, class_name: 'RottaAnnouncementReceipt', foreign_key: :announcement_id, inverse_of: :announcement, dependent: :delete_all

  validates :kind, inclusion: { in: KINDS }
  validates :title, presence: true, length: { maximum: 80 }
  validates :body, presence: true, length: { maximum: 1_500 }
end
