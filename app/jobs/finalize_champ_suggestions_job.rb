# frozen_string_literal: true

class FinalizeChampSuggestionsJob < ApplicationJob
  # the dossier was deleted in the meantime
  discard_on ActiveJob::DeserializationError

  def perform(dossier)
    dossier.finalize_champ_suggestions!
  end
end
