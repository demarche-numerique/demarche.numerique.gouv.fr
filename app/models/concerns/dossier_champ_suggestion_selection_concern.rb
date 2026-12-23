# frozen_string_literal: true

# Picks the suggestions to insert for a brouillon: the values its usager already gave
# in their dossiers on partner procedures, ranked, deduplicated and validated.
#
# Vocabulary: the target is a champ of this brouillon; a partner champ is the champ of a
# partner procedure matched with it; the source is what is read from the usager's dossiers.
module DossierChampSuggestionSelectionConcern
  extend ActiveSupport::Concern

  # A partner champ confirmed as asking what the target asks.
  ChampSuggestionMatchedChamp = Data.define(:target_type_de_champ, :partner_stable_id, :partner_procedure_id, :score, :namespace)
  # A dossier of the usager on a partner procedure.
  ChampSuggestionSourceDossier = Data.define(:id, :procedure_id, :depose_at)
  # A champ of a source dossier, as stored.
  ChampSuggestionSourceChamp = Data.define(:id, :type, :value)
  # The value of a source dossier, converted for the target.
  ChampSuggestionCandidate = Data.define(:matched_champ, :source_dossier, :source_champ_id, :payload, :dedup_key)

  def champ_suggestions_to_insert
    partner_ids = procedure.champ_suggestion_partner_ids
    return [] if partner_ids.empty?

    matched_champs = champ_suggestion_matched_champs(partner_ids)
    return [] if matched_champs.empty?

    source_dossiers = champ_suggestion_source_dossiers(matched_champs.map(&:partner_procedure_id).uniq)
    return [] if source_dossiers.empty?

    source_champs = champ_suggestion_source_champs(source_dossiers.map(&:id), matched_champs.map(&:partner_stable_id).uniq)

    matched_champs.group_by(&:target_type_de_champ).flat_map do |target_type_de_champ, matched_champs_of_target|
      candidates = source_dossiers.filter_map { champ_suggestion_best_candidate(matched_champs_of_target, it, source_champs) }
      champ_suggestions_to_insert_for(target_type_de_champ, candidates)
    end
  end

  private

  def champ_suggestion_matched_champs(partner_ids)
    target_type_de_champs_by_stable_id = revision.public_root_type_de_champs.index_by(&:stable_id)

    TypeDeChampMatch.pairing(procedure.id, partner_ids).filter_map do |match|
      side = match.seen_from(procedure.id)
      target_type_de_champ = target_type_de_champs_by_stable_id[side.stable_id]
      namespace = target_type_de_champ && ChampMatching::ComparableValue::COMPARISON_NAMESPACES[target_type_de_champ.type_champ]
      next if namespace.nil? || !ChampSuggestion.suggestable?(namespace) || !match.confirmed?(namespace)

      ChampSuggestionMatchedChamp.new(target_type_de_champ:, partner_stable_id: side.partner_stable_id, partner_procedure_id: side.partner_procedure_id, score: match.score, namespace:)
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

  # { [dossier_id, stable_id] => ChampSuggestionSourceChamp }, read in one query.
  def champ_suggestion_source_champs(dossier_ids, stable_ids)
    ChampData
      .where(dossier_id: dossier_ids, stable_id: stable_ids, stream: Dossier::MAIN_STREAM, private: false, row_id: nil, type: ChampSuggestion::TYPE_CHAMP_BY_CHAMP_CLASS.keys)
      .pluck(:dossier_id, :stable_id, :id, :type, :value)
      .to_h { |dossier_id, stable_id, id, type, value| [[dossier_id, stable_id], ChampSuggestionSourceChamp.new(id:, type:, value:)] }
  end

  # One candidate per source dossier at most: the value of its best-scored partner champ that carries over.
  def champ_suggestion_best_candidate(matched_champs, source_dossier, source_champs)
    matched_champs
      .filter { it.partner_procedure_id == source_dossier.procedure_id }
      .sort_by { -it.score }
      .lazy
      .filter_map { champ_suggestion_candidate(it, source_dossier, source_champs[[source_dossier.id, it.partner_stable_id]]) }
      .first
  end

  # nil when the source champ is missing, of another kind, ignored by the matching, or not convertible.
  def champ_suggestion_candidate(matched_champ, source_dossier, source_champ)
    return if source_champ.nil? || ChampMatching::ComparableValue::CHAMP_TYPES.fetch(source_champ.type) != matched_champ.namespace
    return if ChampMatching::ComparableValue.call(namespace: matched_champ.namespace, value: source_champ.value).blank?

    payload = ChampSuggestion.class_for(matched_champ.namespace).payload_from(
      source_champ.value,
      source_type_champ: ChampSuggestion::TYPE_CHAMP_BY_CHAMP_CLASS.fetch(source_champ.type),
      target_type_champ: matched_champ.target_type_de_champ.type_champ
    )
    return if payload.nil?

    dedup_key = champ_suggestion_dedup_key(matched_champ, source_champ.value, payload)
    ChampSuggestionCandidate.new(matched_champ:, source_dossier:, source_champ_id: source_champ.id, payload:, dedup_key:)
  end

  # Two values the matching deems equal are one suggestion. The matching compares days:
  # a datetime target keeps two times of the same day apart.
  def champ_suggestion_dedup_key(matched_champ, source_value, payload)
    return payload.fetch('value') if matched_champ.target_type_de_champ.type_champ == 'datetime'

    ChampMatching::ComparableValue.call(namespace: matched_champ.namespace, value: source_value)
  end

  # Ranked by score then recency, 3 valid ones at most. Deduplicated after the validation:
  # a variant the target rejects must not evict one it accepts.
  def champ_suggestions_to_insert_for(target_type_de_champ, candidates)
    ranked = candidates.sort_by { [-it.matched_champ.score, -it.source_dossier.depose_at.to_f, -it.source_dossier.id] }
    seen_valid, seen_invalid = Set.new, Set.new
    to_insert = []

    ranked.each do |candidate|
      next if seen_valid.include?(candidate.dedup_key)

      errors = champ_suggestion_validation_errors(target_type_de_champ, candidate.payload)
      if errors.empty?
        seen_valid << candidate.dedup_key
        to_insert << champ_suggestion_attributes(target_type_de_champ, candidate, position: seen_valid.size)
      elsif seen_invalid.add?(candidate.dedup_key)
        to_insert << champ_suggestion_attributes(target_type_de_champ, candidate, validation_errors: errors)
      end
      break if seen_valid.size == ChampSuggestion::MAX_PER_CHAMP
    end

    to_insert
  end

  # A rejected value keeps its error kinds, never its payload.
  def champ_suggestion_attributes(target_type_de_champ, candidate, position: nil, validation_errors: nil)
    {
      dossier_id: id,
      source_dossier_id: candidate.source_dossier.id,
      procedure_id: procedure.id,
      source_procedure_id: candidate.source_dossier.procedure_id,
      stable_id: target_type_de_champ.stable_id,
      type_champ: target_type_de_champ.type_champ,
      source_champ_id: candidate.source_champ_id,
      position:,
      score: candidate.matched_champ.score,
      type: ChampSuggestion.class_for(candidate.matched_champ.namespace).sti_name,
      payload: validation_errors ? nil : candidate.payload,
      validation_errors:,
    }
  end

  # Built in memory and never saved. Visibility is pinned to true: a conditional
  # champ hidden in an empty brouillon would skip its validations, and computing
  # it would read the dossier's champs.
  def champ_suggestion_validation_errors(target_type_de_champ, champ_attributes)
    champ = target_type_de_champ.build_champ(dossier: self)
    champ.define_singleton_method(:visible?) { true }
    champ.assign_attributes(champ_attributes)
    champ.validate(:champ_value)

    champ.errors.details.values.flatten.map { it[:error].to_s }.uniq
  end
end
