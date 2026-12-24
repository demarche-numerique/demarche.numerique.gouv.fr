# frozen_string_literal: true

# Values the usager gave in their other dossiers, offered while they fill a brouillon.
module DossierChampSuggestionsConcern
  extend ActiveSupport::Concern

  def build_champ_suggestions!
    return if !champ_suggestions_buildable? || user_id.nil? || prefilled? || !procedure.feature_enabled?(:champ_matching)

    # Selected outside the lock: every autosave touches the dossier row and would wait behind it.
    owner_id = user_id
    to_insert = champ_suggestions_to_insert

    # The locked row sees an owner change (transfer, merge, recovery) or a build made meanwhile;
    # locking self would reload it and drop the champs preloaded for the page.
    transaction do
      unchanged = Dossier.where(id:, user_id: owner_id, state: Dossier.states.fetch(:brouillon), for_tiers: false, champ_suggestions_built_at: nil).lock.exists?
      if unchanged
        ChampSuggestion.insert_all(to_insert) if to_insert.any?
        update_columns(champ_suggestions_built_at: Time.zone.now)
      end
    end
    reset_champ_suggestions_cache
  end

  # Offered only while the usager fills their own brouillon.
  def champ_suggestions_for(type_de_champ)
    return [] if !brouillon? || for_tiers? || !procedure.feature_enabled?(:champ_matching)

    suggestions = champ_suggestions_by_stable_id.fetch(type_de_champ.stable_id, [])
    suggestions.filter { it.applicable_to?(type_de_champ) && champ_matching_enabled_for?(it.source_procedure_id) }
  end

  # Suggestions are a help: their failure is reported, never raised to the form page.
  def without_failing_on_champ_suggestions(fallback = nil)
    yield
  rescue StandardError => e
    Sentry.set_tags(dossier: id)
    Sentry.capture_exception(e)
    fallback
  end

  def reload(...)
    super.tap { reset_champ_suggestions_cache }
  end

  def mark_champ_suggestion_accepted!(suggestion)
    transaction do
      champ_suggestions.where(stable_id: suggestion.stable_id).where.not(id: suggestion.id).update_all(accepted_at: nil)
      suggestion.update_columns(accepted_at: Time.zone.now)
    end
    reset_champ_suggestions_cache
  end

  def finalize_champ_suggestions!
    pending = champ_suggestions.where(outcome: nil, validation_errors: nil).to_a
    return if pending.empty?

    deposited = champ_suggestion_deposited_values(pending.map(&:stable_id).uniq)

    by_outcome = pending.group_by do |suggestion|
      champ_suggestion_outcome(suggestion, same: champ_suggestion_same_value?(suggestion, deposited[suggestion.stable_id]))
    end

    # Only the pending rows still hold a copied value.
    by_outcome.each { |outcome, suggestions| ChampSuggestion.where(id: suggestions.map(&:id)).update_all(outcome:, payload: nil) }
    reset_champ_suggestions_cache
  end

  def purge_champ_suggestions!
    # As a source too: a dossier for someone else no longer feeds the other brouillons.
    ChampSuggestion.purge_for([id])
    reset_champ_suggestions_cache
  end

  private

  # Once per brouillon, whatever it finds: by the job of its creation, or by its first display.
  def champ_suggestions_buildable? = brouillon? && !for_tiers? && champ_suggestions_built_at.nil?

  # A source the session could not open (FranceConnect+ guard) is not shown either.
  def champ_suggestions_by_stable_id
    # A failure is kept for the request: every champ of the page asks again.
    @champ_suggestions_by_stable_id ||= without_failing_on_champ_suggestions({}) do
      unreachable = Dossier.where(id: champ_suggestions.select(:source_dossier_id)).unreachable_from_session(Current.user_session)
      champ_suggestions.displayable.where.not(source_dossier_id: unreachable.select(:id)).order(:position).group_by(&:stable_id)
    end
  end

  def reset_champ_suggestions_cache
    @champ_suggestions_by_stable_id = @champ_matching_enabled_by_procedure = nil
  end

  def champ_matching_enabled_for?(procedure_id)
    @champ_matching_enabled_by_procedure ||= Hash.new { |cache, id| cache[id] = without_failing_on_champ_suggestions(false) { Flipper.enabled?(:champ_matching, ProcedureFlipperActor.new(id)) } }
    @champ_matching_enabled_by_procedure[procedure_id]
  end

  def champ_suggestion_outcome(suggestion, same:)
    if suggestion.accepted?
      same ? :accepted_kept : :accepted_edited
    else
      same ? :typed_same : :ignored
    end
  end

  # The deposited value is the suggested one, compared as the suggestions are deduplicated.
  def champ_suggestion_same_value?(suggestion, deposited)
    return false if deposited.nil?

    deposited_key = suggestion.class.comparison_key(*deposited)
    deposited_key.present? && deposited_key == suggestion.class.comparison_key(suggestion.type_champ, suggestion.value)
  end

  # { stable_id => [type_champ, value] } of the MAIN stream. A champ whose type left the
  # suggestable ones on a rebase counts as not deposited.
  def champ_suggestion_deposited_values(stable_ids)
    ChampData
      .where(dossier_id: id, stream: Dossier::MAIN_STREAM, private: false, row_id: nil, stable_id: stable_ids, type: ChampSuggestion::CHAMP_TYPES)
      .pluck(:stable_id, :type, :value)
      .to_h { |stable_id, type, value| [stable_id, [TypeDeChamp::CHAMP_TYPE_TO_TYPE_CHAMP.fetch(type), value]] }
  end
end
