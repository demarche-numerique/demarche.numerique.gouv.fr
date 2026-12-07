# frozen_string_literal: true

class BuildChampSuggestionsJob < ApplicationJob
  queue_as :critical

  def perform(dossier)
    dossier.build_champ_suggestions!
  end
end
