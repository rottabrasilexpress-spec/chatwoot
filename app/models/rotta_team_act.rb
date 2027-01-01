class RottaTeamAct < ApplicationRecord
  def readonly?
    persisted?
  end
end
