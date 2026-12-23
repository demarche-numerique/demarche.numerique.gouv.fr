# frozen_string_literal: true

# Values the usager gave in their other dossiers, offered while they fill a brouillon.
module DossierChampSuggestionsConcern
  extend ActiveSupport::Concern

  def build_champ_suggestions!
    return if !champ_suggestions_buildable? || user.blank? || prefilled? || !procedure.feature_enabled?(:champ_matching)

    # Selected outside the lock: every autosave touches the dossier row and would wait behind it.
    to_insert = champ_suggestions_to_insert
    return if to_insert.empty?

    # The locked row sees a deposit or a change to for_tiers made meanwhile; locking
    # self would reload it and drop the champs preloaded for the page.
    transaction do
      unchanged = Dossier.where(id:, state: Dossier.states.fetch(:brouillon), for_tiers: false).lock.exists?
      ChampSuggestion.insert_all(to_insert) if unchanged && !champ_suggestions.exists?
    end
  end

  # Suggestions are a help: their failure is reported, never raised to the form page.
  def without_failing_on_champ_suggestions(fallback = nil)
    yield
  rescue StandardError => e
    Sentry.set_tags(dossier: id)
    Sentry.capture_exception(e)
    fallback
  end

  private

  def champ_suggestions_buildable? = brouillon? && !for_tiers? && !champ_suggestions.exists?
end
