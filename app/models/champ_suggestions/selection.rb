# frozen_string_literal: true

module ChampSuggestions
  # The rows to insert for a brouillon: the values its usager already gave on
  # partner procedures, ranked, deduplicated and validated against the target champ.
  class Selection
    TYPE_CHAMP_BY_CLASS_NAME = ChampMatching::ComparableValue::COMPARISON_NAMESPACES.keys
      .index_by { TypeDeChamp.type_champ_to_champ_class_name(it) }
      .freeze

    Couple = Struct.new(:source_stable_id, :source_procedure_id, :score, :namespace)
    Candidate = Struct.new(:champ_id, :dossier_id, :procedure_id, :depose_at, :score, :comparable, :source_payload)

    def initialize(dossier)
      @dossier = dossier
    end

    def rows
      partner_ids = @dossier.procedure.champ_suggestion_partner_ids
      return [] if partner_ids.empty?

      couples = couples_by_target(partner_ids)
      return [] if couples.empty?

      all_couples = couples.values.flatten
      sources = source_dossiers(all_couples.map(&:source_procedure_id).uniq)
      return [] if sources.empty?

      values = values_of(sources.keys, all_couples.map(&:source_stable_id).uniq)

      couples.flat_map { |stable_id, target_couples| rows_for(stable_id, target_couples, sources, values) }
    end

    private

    def target_types_de_champ
      @target_types_de_champ ||= @dossier.revision.public_root_type_de_champs.index_by(&:stable_id)
    end

    # { target stable_id => [Couple] }, oriented from this procedure to the partners
    def couples_by_target(partner_ids)
      procedure_id = @dossier.procedure.id

      TypeDeChampMatch.pairing(procedure_id, partner_ids).each_with_object({}) do |match, acc|
        stable_id, source_stable_id, source_procedure_id = match.oriented_from(procedure_id)

        type_de_champ = target_types_de_champ[stable_id]
        namespace = type_de_champ && ChampMatching::ComparableValue::COMPARISON_NAMESPACES[type_de_champ.type_champ]
        next if namespace.nil? || !ChampSuggestion.suggestable?(namespace) || !match.confirmed?(namespace)

        (acc[stable_id] ||= []) << Couple.new(source_stable_id, source_procedure_id, match.score, namespace)
      end
    end

    # { dossier_id => [procedure_id, depose_at] }: the dossiers the matching read, the most recent ones per procedure
    def source_dossiers(procedure_ids)
      ProcedureUserOverlap.eligible_dossiers
        .where(user_id: @dossier.user_id)
        .visible_by_user
        .where(procedure_revisions: { procedure_id: procedure_ids })
        .order_by_depose_at
        .pluck(:id, :depose_at, ChampMatchingConcern::PROCEDURE_ID)
        .group_by(&:last)
        .values
        .flat_map { it.first(ChampMatchingConcern::MAX_DOSSIERS_PER_USER_AND_PROCEDURE) }
        .to_h { |id, depose_at, procedure_id| [id, [procedure_id, depose_at]] }
    end

    # { [dossier_id, stable_id] => [id, type, value, value_json, external_id] }
    def values_of(dossier_ids, stable_ids)
      ChampData
        .where(dossier_id: dossier_ids, stable_id: stable_ids, stream: Dossier::MAIN_STREAM, private: false, row_id: nil, type: TYPE_CHAMP_BY_CLASS_NAME.keys)
        .pluck(:dossier_id, :stable_id, :id, :type, :value, ChampMatchingConcern::ADDRESS_VALUE_JSON, :external_id)
        .to_h { |dossier_id, stable_id, *rest| [[dossier_id, stable_id], rest] }
    end

    def rows_for(stable_id, couples, sources, values)
      type_de_champ = target_types_de_champ.fetch(stable_id)
      klass = ChampSuggestion.class_for(couples.first.namespace)

      candidates = candidates_for(type_de_champ, couples, sources, values)
        .sort_by { [-it.score, -it.depose_at.to_f, -it.dossier_id] }

      # Deduplicated after the validation: a variant the target rejects must not evict one it accepts.
      seen_valid, seen_invalid = Set.new, Set.new
      valid_count = 0
      candidates.each_with_object([]) do |candidate, rows|
        break rows if valid_count == ChampSuggestion::MAX_PER_CHAMP
        next if seen_valid.include?(candidate.comparable)

        errors = validation_errors_for(type_de_champ, candidate.source_payload['attributes'])
        valid = errors.empty?
        next if !(valid ? seen_valid : seen_invalid).add?(candidate.comparable)
        valid_count += 1 if valid

        rows << {
          dossier_id: @dossier.id,
          source_dossier_id: candidate.dossier_id,
          procedure_id: @dossier.procedure.id,
          source_procedure_id: candidate.procedure_id,
          stable_id:,
          type_champ: type_de_champ.type_champ,
          source_champ_id: candidate.champ_id,
          position: valid ? valid_count : nil,
          score: candidate.score,
          type: klass.sti_name,
          source_payload: valid ? candidate.source_payload : nil,
          validation_errors: valid ? nil : errors,
        }
      end
    end

    # The best couple per source dossier whose value carries over to the target.
    def candidates_for(type_de_champ, couples, sources, values)
      sources.filter_map do |dossier_id, (procedure_id, depose_at)|
        couples
          .filter { it.source_procedure_id == procedure_id }
          .sort_by { -it.score }
          .lazy
          .filter_map { candidate_for(it, type_de_champ, dossier_id, procedure_id, depose_at, values[[dossier_id, it.source_stable_id]]) }
          .first
      end
    end

    def candidate_for(couple, type_de_champ, dossier_id, procedure_id, depose_at, (champ_id, type, value, value_json, external_id))
      return if type.nil?

      return if ChampMatching::ComparableValue::CHAMP_TYPES.fetch(type) != couple.namespace

      comparable = ChampMatching::ComparableValue.call(namespace: couple.namespace, value:, value_json:, external_id:)
      return if comparable.blank?

      # Before the deduplication: a value the target cannot take must not evict one it can.
      source_payload = ChampSuggestion.class_for(couple.namespace).source_payload_from(
        value:, value_json:, external_id:,
        source_type_champ: TYPE_CHAMP_BY_CLASS_NAME.fetch(type), target_type_champ: type_de_champ.type_champ
      )
      return if source_payload.nil?

      Candidate.new(champ_id, dossier_id, procedure_id, depose_at, couple.score, comparable, source_payload)
    end

    # Built in memory and never saved. Visibility is pinned to true: a conditional
    # champ hidden in an empty brouillon would skip its validations, and computing
    # it would read the dossier's champs.
    def validation_errors_for(type_de_champ, attributes)
      champ = type_de_champ.build_champ(dossier: @dossier)
      champ.define_singleton_method(:visible?) { true }
      champ.assign_attributes(attributes)
      champ.validate(:champ_value)

      champ.errors.details.values.flatten.map { it[:error].to_s }.uniq
    end
  end
end
