class RottaAnnouncementReceipt < ApplicationRecord
  belongs_to :announcement, class_name: 'RottaAnnouncement', inverse_of: :receipts
  belongs_to :user
end
