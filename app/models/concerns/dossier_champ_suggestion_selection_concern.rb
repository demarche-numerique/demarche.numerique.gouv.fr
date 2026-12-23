# frozen_string_literal: true

# The suggestions to insert for a brouillon, as attributes: the values its usager
# already gave on partner procedures, ranked, deduplicated and validated against the target champ.
module DossierChampSuggestionSelectionConcern
  extend ActiveSupport::Concern

  CHAMP_SUGGESTION_TYPE_CHAMP_BY_CLASS_NAME = ChampMatching::ComparableValue::COMPARISON_NAMESPACES.keys
    .index_by { TypeDeChamp.type_champ_to_champ_class_name(it) }
    .freeze

  # A champ of a partner procedure matched with a champ of the brouillon.
  ChampSuggestionMatchedChamp = Data.define(:source_stable_id, :source_procedure_id, :score, :namespace)
  # A dossier of the usager on a partner procedure, read for its values.
  ChampSuggestionSourceDossier = Data.define(:id, :procedure_id, :depose_at)
  # The value of a champ in a source dossier, as stored.
  ChampSuggestionSourceValue = Data.define(:champ_id, :type, :value, :value_json, :external_id)
  # A value of a source dossier, converted for the champ of the brouillon.
  ChampSuggestionCandidate = Data.define(:source_dossier, :matched_champ, :champ_id, :comparable, :source_payload)

  def champ_suggestions_to_insert
    partner_ids = procedure.champ_suggestion_partner_ids
    return [] if partner_ids.empty?

    target_type_de_champs_by_stable_id = revision.public_root_type_de_champs.index_by(&:stable_id)
    matched_champs_by_target_stable_id = champ_suggestion_matched_champs_by_target_stable_id(target_type_de_champs_by_stable_id, partner_ids)
    return [] if matched_champs_by_target_stable_id.empty?

    all_matched_champs = matched_champs_by_target_stable_id.values.flatten
    source_dossiers = champ_suggestion_source_dossiers(all_matched_champs.map(&:source_procedure_id).uniq)
    return [] if source_dossiers.empty?

    values = champ_suggestion_source_values(source_dossiers.map(&:id), all_matched_champs.map(&:source_stable_id).uniq)

    matched_champs_by_target_stable_id.flat_map do |stable_id, matched_champs|
      type_de_champ = target_type_de_champs_by_stable_id.fetch(stable_id)
      # One value per source dossier, at most.
      candidates = source_dossiers.filter_map { champ_suggestion_best_candidate(type_de_champ, matched_champs, it, values) }
      champ_suggestions_to_insert_for(type_de_champ, candidates)
    end
  end

  private

  # { target stable_id => [ChampSuggestionMatchedChamp] }: the confirmed matches, read from the side of this procedure.
  def champ_suggestion_matched_champs_by_target_stable_id(target_type_de_champs_by_stable_id, partner_ids)
    TypeDeChampMatch.pairing(procedure.id, partner_ids).each_with_object({}) do |match, acc|
      side = match.seen_from(procedure.id)

      type_de_champ = target_type_de_champs_by_stable_id[side.stable_id]
      namespace = type_de_champ && ChampMatching::ComparableValue::COMPARISON_NAMESPACES[type_de_champ.type_champ]
      next if namespace.nil? || !ChampSuggestion.suggestable?(namespace) || !match.confirmed?(namespace)

      (acc[side.stable_id] ||= []) << ChampSuggestionMatchedChamp.new(source_stable_id: side.partner_stable_id, source_procedure_id: side.partner_procedure_id, score: match.score, namespace:)
    end
  end

  # The dossiers the matching read, the most recent ones per procedure.
  # A dossier received by transfer holds the values of its previous owner: it suggests nothing.
  def champ_suggestion_source_dossiers(procedure_ids)
    ProcedureUserOverlap.eligible_dossiers
      .where(user_id:)
      .visible_by_user
      .where.not(DossierTransferLog.where('dossier_transfer_logs.dossier_id = dossiers.id').arel.exists)
      .where(procedure_revisions: { procedure_id: procedure_ids })
      .order_by_depose_at
      .pluck(:id, :depose_at, ChampMatchingConcern::PROCEDURE_ID)
      .group_by(&:last)
      .values
      .flat_map { it.first(ChampMatchingConcern::MAX_DOSSIERS_PER_USER_AND_PROCEDURE) }
      .map { |id, depose_at, procedure_id| ChampSuggestionSourceDossier.new(id:, procedure_id:, depose_at:) }
  end

  # { [dossier_id, stable_id] => ChampSuggestionSourceValue }, read in one query.
  def champ_suggestion_source_values(dossier_ids, stable_ids)
    ChampData
      .where(dossier_id: dossier_ids, stable_id: stable_ids, stream: Dossier::MAIN_STREAM, private: false, row_id: nil, type: CHAMP_SUGGESTION_TYPE_CHAMP_BY_CLASS_NAME.keys)
      .pluck(:dossier_id, :stable_id, :id, :type, :value, ChampMatchingConcern::ADDRESS_VALUE_JSON, :external_id)
      .to_h { |dossier_id, stable_id, *value| [[dossier_id, stable_id], ChampSuggestionSourceValue.new(*value)] }
  end

  # The matched champ with the best score whose value in this dossier carries over to the target.
  def champ_suggestion_best_candidate(type_de_champ, matched_champs, source_dossier, values)
    matched_champs
      .filter { it.source_procedure_id == source_dossier.procedure_id }
      .sort_by { -it.score }
      .lazy
      .filter_map { champ_suggestion_candidate(type_de_champ, it, source_dossier, values[[source_dossier.id, it.source_stable_id]]) }
      .first
  end

  # The value converted for the target, or nil: empty, of another kind, or not convertible.
  def champ_suggestion_candidate(type_de_champ, matched_champ, source_dossier, source_value)
    return if source_value.nil?

    return if ChampMatching::ComparableValue::CHAMP_TYPES.fetch(source_value.type) != matched_champ.namespace

    stored = source_value.to_h.slice(:value, :value_json, :external_id)
    comparable = ChampMatching::ComparableValue.call(namespace: matched_champ.namespace, **stored)
    return if comparable.blank?

    # Before the deduplication: a value the target cannot take must not evict one it can.
    source_payload = ChampSuggestion.class_for(matched_champ.namespace).source_payload_from(
      **stored,
      source_type_champ: CHAMP_SUGGESTION_TYPE_CHAMP_BY_CLASS_NAME.fetch(source_value.type), target_type_champ: type_de_champ.type_champ
    )
    return if source_payload.nil?

    # The matching compares days: a datetime target keeps two times of the same day apart.
    comparable = source_payload.dig('attributes', 'value') if type_de_champ.type_champ == 'datetime'

    ChampSuggestionCandidate.new(source_dossier:, matched_champ:, champ_id: source_value.champ_id, comparable:, source_payload:)
  end

  # Ranked by score then recency, 3 valid ones at most. Deduplicated after the validation:
  # a variant the target rejects must not evict one it accepts.
  def champ_suggestions_to_insert_for(type_de_champ, candidates)
    ranked = candidates.sort_by { [-it.matched_champ.score, -it.source_dossier.depose_at.to_f, -it.source_dossier.id] }

    seen_valid, seen_invalid = Set.new, Set.new
    valid_count = 0
    ranked.each_with_object([]) do |candidate, to_insert|
      break to_insert if valid_count == ChampSuggestion::MAX_PER_CHAMP
      next if seen_valid.include?(candidate.comparable)

      errors = champ_suggestion_validation_errors(type_de_champ, candidate.source_payload['attributes'])
      valid = errors.empty?
      next if !(valid ? seen_valid : seen_invalid).add?(candidate.comparable)
      valid_count += 1 if valid

      to_insert << champ_suggestion_attributes(type_de_champ, candidate, position: valid ? valid_count : nil, validation_errors: valid ? nil : errors)
    end
  end

  # A rejected value keeps its error kinds, never its payload.
  def champ_suggestion_attributes(type_de_champ, candidate, position:, validation_errors:)
    {
      dossier_id: id,
      source_dossier_id: candidate.source_dossier.id,
      procedure_id: procedure.id,
      source_procedure_id: candidate.source_dossier.procedure_id,
      stable_id: type_de_champ.stable_id,
      type_champ: type_de_champ.type_champ,
      source_champ_id: candidate.champ_id,
      position:,
      score: candidate.matched_champ.score,
      type: ChampSuggestion.class_for(candidate.matched_champ.namespace).sti_name,
      source_payload: validation_errors ? nil : candidate.source_payload,
      validation_errors:,
    }
  end

  # Built in memory and never saved. Visibility is pinned to true: a conditional
  # champ hidden in an empty brouillon would skip its validations, and computing
  # it would read the dossier's champs.
  def champ_suggestion_validation_errors(type_de_champ, attributes)
    champ = type_de_champ.build_champ(dossier: self)
    champ.define_singleton_method(:visible?) { true }
    champ.assign_attributes(attributes)
    champ.validate(:champ_value)

    champ.errors.details.values.flatten.map { it[:error].to_s }.uniq
  end
end
