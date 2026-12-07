# frozen_string_literal: true

class Profile::APITokensTableComponent < ApplicationComponent
  def initialize(labelledby:, rows:, actions: true)
    @labelledby = labelledby
    @rows = rows
    @actions = actions
  end
end
