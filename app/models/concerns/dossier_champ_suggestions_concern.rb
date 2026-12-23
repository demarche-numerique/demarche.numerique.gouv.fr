# frozen_string_literal: true

# Values the usager gave in their other dossiers, offered while they fill a brouillon.
module DossierChampSuggestionsConcern
  extend ActiveSupport::Concern

  def build_champ_suggestions!
    return if !champ_suggestions_buildable? || user.blank? || prefilled? || !procedure.feature_enabled?(:champ_matching)

    # Selected outside the lock: every autosave touches the dossier row and would wait behind it.
    owner_id = user_id
    to_insert = champ_suggestions_to_insert
    return if to_insert.empty?

    # The locked row sees an owner change (transfer, merge, recovery) made meanwhile; locking
    # self would reload it and drop the champs preloaded for the page.
    transaction do
      unchanged = Dossier.where(id:, user_id: owner_id, state: Dossier.states.fetch(:brouillon), for_tiers: false).lock.exists?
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

  def finalize_champ_suggestions!
    pending = champ_suggestions.where(outcome: nil, validation_errors: nil).to_a
    return if pending.empty?

    deposited = deposited_comparables(pending.map(&:stable_id).uniq)

    by_outcome = pending.group_by do |suggestion|
      deposited_value = deposited[suggestion.stable_id]
      champ_suggestion_outcome(suggestion, same: deposited_value.present? && deposited_value == comparable_of(suggestion))
    end

    # Only the pending rows still hold a copied value.
    by_outcome.each { |outcome, suggestions| ChampSuggestion.where(id: suggestions.map(&:id)).update_all(outcome:, source_payload: nil) }
  end

  def purge_champ_suggestions!
    # As a source too: a dossier for someone else no longer feeds the other brouillons.
    ChampSuggestion.purge_for([id])
  end

  private

  def champ_suggestions_buildable? = brouillon? && !for_tiers? && !champ_suggestions.exists?

  def champ_suggestion_outcome(suggestion, same:)
    if suggestion.accepted?
      same ? :accepted_kept : :accepted_edited
    else
      same ? :typed_same : :ignored
    end
  end

  # The suggestion only knows the form attributes it would replay, whatever its type.
  def comparable_of(suggestion)
    attributes = suggestion.attributes_for
    outcome_comparable(
      ChampMatching::ComparableValue::COMPARISON_NAMESPACES.fetch(suggestion.type_champ),
      datetime: suggestion.type_champ == 'datetime',
      value: attributes['value'],
      value_json: attributes['address'],
      external_id: attributes['external_id']
    )
  end

  # The matching compares a datetime by its day only: an edited time must count as an edit here.
  def outcome_comparable(namespace, datetime:, value:, value_json:, external_id:)
    return (Time.zone.iso8601(value).to_i if value.present?) if datetime

    ChampMatching::ComparableValue.call(namespace:, value:, value_json:, external_id:)
  rescue ArgumentError
    nil
  end

  # stable_id => comparable of the MAIN stream value.
  # A champ whose type left the comparable ones on a rebase counts as not deposited.
  def deposited_comparables(stable_ids)
    ChampData
      .where(dossier_id: id, stream: Dossier::MAIN_STREAM, private: false, row_id: nil, stable_id: stable_ids, type: ChampMatching::ComparableValue::CHAMP_TYPES.keys)
      .pluck(:stable_id, :type, :value, ChampMatchingConcern::ADDRESS_VALUE_JSON, :external_id)
      .to_h do |stable_id, type, value, value_json, external_id|
        namespace = ChampMatching::ComparableValue::CHAMP_TYPES.fetch(type)
        [stable_id, outcome_comparable(namespace, datetime: type == 'Champs::DatetimeChamp', value:, value_json:, external_id:)]
      end
  end
end
