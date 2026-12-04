# frozen_string_literal: true

class FinalizeChampSuggestionsJob < ApplicationJob
  def perform(dossier)
    dossier.finalize_champ_suggestions!
  end
end
