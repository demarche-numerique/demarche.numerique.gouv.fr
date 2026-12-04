# frozen_string_literal: true

class BuildChampSuggestionsJob < ApplicationJob
  queue_as :critical

  # the dossier was deleted in the meantime
  discard_on ActiveJob::DeserializationError

  def perform(dossier)
    dossier.build_champ_suggestions!
  end
end
