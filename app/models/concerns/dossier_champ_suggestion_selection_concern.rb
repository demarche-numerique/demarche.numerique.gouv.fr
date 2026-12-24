# frozen_string_literal: true

# Picks the suggestions to insert for a brouillon: the values its usager already gave
# in their dossiers on the procedures paired with this one, ranked, deduplicated and validated.
#
# Vocabulary: the target is a champ of this brouillon; the source is where its values come from:
# the champ of a procedure the matching pairs with it, and the dossiers of the usager there.
module DossierChampSuggestionSelectionConcern
  extend ActiveSupport::Concern

  # A champ of the brouillon and a source champ, confirmed by the matching as asking the same thing.
  ChampSuggestionPairing = Data.define(:target_type_de_champ, :source_stable_id, :source_procedure_id, :score, :namespace) do
    def suggestion_class = ChampSuggestion.class_for(namespace)
  end
  # A dossier of the usager on a source procedure.
  ChampSuggestionSourceDossier = Data.define(:id, :procedure_id, :depose_at)
  # A champ of a source dossier whose value the matching compares.
  ChampSuggestionSourceChamp = Data.define(:id, :type_champ, :namespace, :value)
  # The value of a source dossier, converted for the target.
  ChampSuggestionCandidate = Data.define(:pairing, :source_dossier, :source_champ, :payload) do
    # The best match first, then the most recent dossier.
    def rank = [-pairing.score, -source_dossier.depose_at.to_f, -source_dossier.id]

    # Two values the matching deems equal are one suggestion.
    def dedup_key = pairing.suggestion_class.comparison_key(pairing.target_type_de_champ.type_champ, payload.fetch('value'))
  end

  def champ_suggestions_to_insert
    source_procedure_ids = procedure.champ_suggestion_source_procedure_ids
    return [] if source_procedure_ids.empty?

    pairings = champ_suggestion_pairings(source_procedure_ids)
    return [] if pairings.empty?

    source_dossiers = champ_suggestion_source_dossiers(pairings.map(&:source_procedure_id).uniq)
    return [] if source_dossiers.empty?

    source_champs = champ_suggestion_source_champs(source_dossiers.map(&:id), pairings.map(&:source_stable_id).uniq)

    champ_suggestion_candidates(pairings, source_dossiers, source_champs)
      .sort_by(&:rank)
      .group_by { it.pairing.target_type_de_champ }
      .flat_map do |target_type_de_champ, candidates|
        # One value per source dossier, that of its best-scored pairing, even if another dossier gives it too.
        champ_suggestions_to_insert_for(target_type_de_champ, candidates.uniq { it.source_dossier.id })
      end
  end

  private

  def champ_suggestion_pairings(source_procedure_ids)
    target_type_de_champs_by_stable_id = revision.public_root_type_de_champs.index_by(&:stable_id)

    TypeDeChampMatch.pairing(procedure.id, source_procedure_ids).filter_map do |match|
      side = match.seen_from(procedure.id)
      # Not a public root champ of the revision of the brouillon: not offered.
      target_type_de_champ = target_type_de_champs_by_stable_id[side.stable_id]
      next if target_type_de_champ.nil?

      namespace = ChampSuggestion.namespace_for(target_type_de_champ.type_champ)
      next if namespace.nil? || !match.confirmed?(namespace)

      ChampSuggestionPairing.new(target_type_de_champ:, source_stable_id: side.partner_stable_id, source_procedure_id: side.partner_procedure_id, score: match.score, namespace:)
    end
  end

  # The latest deposited dossiers of the usager on each procedure, MAX_DOSSIERS_PER_USER_AND_PROCEDURE at most:
  # unlike the matching, which leaves out a usager having more, it keeps the most recent ones.
  # A dossier received by transfer holds the values of its previous owner: it suggests nothing.
  def champ_suggestion_source_dossiers(procedure_ids)
    ProcedureUserOverlap.eligible_dossiers
      .where(user_id:)
      .visible_by_user
      .where.missing(:transfer_logs)
      .where(procedure_revisions: { procedure_id: procedure_ids })
      .order_by_depose_at(:desc)
      .pluck(:id, :depose_at, ChampMatchingConcern::PROCEDURE_ID)
      .group_by(&:last)
      .values
      .flat_map { it.first(ChampMatchingConcern::MAX_DOSSIERS_PER_USER_AND_PROCEDURE) }
      .map { |id, depose_at, procedure_id| ChampSuggestionSourceDossier.new(id:, procedure_id:, depose_at:) }
  end

  # { [dossier_id, stable_id] => ChampSuggestionSourceChamp }, read in one query.
  # A value the matching ignores (empty, « oui », too short…) is never suggested either.
  def champ_suggestion_source_champs(dossier_ids, stable_ids)
    ChampData
      .where(dossier_id: dossier_ids, stable_id: stable_ids, stream: Dossier::MAIN_STREAM, private: false, row_id: nil, type: ChampSuggestion::CHAMP_TYPES)
      .pluck(:dossier_id, :stable_id, :id, :type, :value)
      .each_with_object({}) do |(dossier_id, stable_id, id, type, value), source_champs|
        namespace = ChampMatching::ComparableValue::CHAMP_TYPES.fetch(type)
        next if ChampMatching::ComparableValue.call(namespace:, value:).blank?

        source_champs[[dossier_id, stable_id]] = ChampSuggestionSourceChamp.new(id:, type_champ: TypeDeChamp::CHAMP_TYPE_TO_TYPE_CHAMP.fetch(type), namespace:, value:)
      end
  end

  # Each value a source dossier holds for a target through one of its pairings, converted for the target.
  def champ_suggestion_candidates(pairings, source_dossiers, source_champs)
    source_dossiers_by_procedure = source_dossiers.group_by(&:procedure_id)

    pairings.flat_map do |pairing|
      source_dossiers_by_procedure.fetch(pairing.source_procedure_id, []).filter_map do |source_dossier|
        source_champ = source_champs[[source_dossier.id, pairing.source_stable_id]]
        # Missing, or of another kind: its type changed in another revision.
        next if source_champ.nil? || source_champ.namespace != pairing.namespace

        payload = pairing.suggestion_class.payload_from(
          source_champ.value, source_type_champ: source_champ.type_champ, target_type_champ: pairing.target_type_de_champ.type_champ
        )
        ChampSuggestionCandidate.new(pairing:, source_dossier:, source_champ:, payload:) if payload
      end
    end
  end

  # The ranked candidates, 3 valid ones at most. Deduplicated after the validation:
  # a variant the target rejects must not evict one it accepts.
  def champ_suggestions_to_insert_for(target_type_de_champ, candidates)
    seen_valid, seen_invalid = Set.new, Set.new
    to_insert = []

    candidates.each do |candidate|
      dedup_key = candidate.dedup_key
      next if seen_valid.include?(dedup_key)

      errors = champ_suggestion_validation_errors(target_type_de_champ, candidate.payload)
      if errors.empty?
        seen_valid << dedup_key
        to_insert << champ_suggestion_attributes(target_type_de_champ, candidate, position: seen_valid.size)
      elsif seen_invalid.add?(dedup_key)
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
      source_champ_id: candidate.source_champ.id,
      position:,
      score: candidate.pairing.score,
      type: candidate.pairing.suggestion_class.sti_name,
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
