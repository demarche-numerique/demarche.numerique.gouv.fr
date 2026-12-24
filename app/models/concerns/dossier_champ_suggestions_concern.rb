# frozen_string_literal: true

# Values the usager gave in their other dossiers, offered while they fill a brouillon.
module DossierChampSuggestionsConcern
  extend ActiveSupport::Concern

  def build_champ_suggestions!
    return if !champ_suggestions_buildable? || user_id.nil? || prefilled? || !procedure.feature_enabled?(:champ_matching)

    # Selected outside the lock: every autosave touches the dossier row and would wait behind it.
    to_insert = champ_suggestions_to_insert

    # The locked row sees a deposit, a change to for_tiers or a build made meanwhile;
    # locking self would reload it and drop the champs preloaded for the page.
    transaction do
      unchanged = Dossier.where(id:, state: Dossier.states.fetch(:brouillon), for_tiers: false, champ_suggestions_built_at: nil).lock.exists?
      if unchanged
        ChampSuggestion.insert_all(to_insert) if to_insert.any?
        update_columns(champ_suggestions_built_at: Time.zone.now)
      end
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

  # Once per brouillon, whatever it finds: by the job of its creation, or by its first display.
  def champ_suggestions_buildable? = brouillon? && !for_tiers? && champ_suggestions_built_at.nil?
end
