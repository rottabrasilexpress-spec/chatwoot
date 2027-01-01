class RottaTeamFinding < ApplicationRecord
  VERDICTS = %w[right wrong].freeze

  validates :verdict, inclusion: { in: VERDICTS }, allow_nil: true
end
