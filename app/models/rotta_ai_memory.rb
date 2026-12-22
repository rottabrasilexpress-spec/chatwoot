# Something the team taught the Pergunte para IA (see
# GlobalAiAssistant::Copilot::Memory).
class RottaAiMemory < ApplicationRecord
  KINDS = %w[regra modelo preferencia].freeze

  belongs_to :account
  belongs_to :user, optional: true

  validates :kind, inclusion: { in: KINDS }
  validates :title, presence: true, length: { maximum: 80 }
  validates :body, presence: true, length: { maximum: 6_000 }

  def card
    { id: id, kind: kind, title: title, body: body, author: user&.name, origin: source.to_h['origin'], updated_at: updated_at.to_i }
  end
end
