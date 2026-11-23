# frozen_string_literal: true

module RevisionComparisonConcern
  extend ActiveSupport::Concern

  def compare_type_de_champs(to_revision)
    # the same types de champ, laid out the same way
    return [] if self == to_revision || type_de_champ_tree == to_revision.type_de_champ_tree

    from_h = type_de_champs.index_by(&:stable_id)
    to_h = to_revision.type_de_champs.index_by(&:stable_id)

    from_sids = from_h.keys
    to_sids = to_h.keys

    removed = (from_sids - to_sids).map { ProcedureRevisionChange::RemoveChamp.new(from_h[_1]) }
    added = (to_sids - from_sids).map { ProcedureRevisionChange::AddChamp.new(to_h[_1]) }

    kept = from_sids.intersection(to_sids)

    moved = moved_stable_ids(kept, from_h, to_h)
      .map { ProcedureRevisionChange::MoveChamp.new(from_h[it], from_h[it].position, to_h[it].position) }

    # the files TypeDeChamp#revision_diff_attributes reads
    TypeDeChamp.preload_attachments(kept.flat_map { [from_h[_1], to_h[_1]] })

    changed = kept
      .map { [from_h[_1], to_h[_1]] }
      .flat_map { |from, to| compare_type_de_champ(from, to, to_revision) }

    (removed + added + moved + changed).sort_by { _1.op == :remove ? from_sids.index(_1.stable_id) : to_sids.index(_1.stable_id) }
  end

  def compare_ineligibilite_rules(new_revision)
    from_ineligibilite_rules = ineligibilite_rules
    to_ineligibilite_rules = new_revision.ineligibilite_rules
    changes = []

    if from_ineligibilite_rules.present? && to_ineligibilite_rules.blank?
      changes << ProcedureRevisionChange::RemoveEligibiliteRuleChange
    elsif from_ineligibilite_rules.blank? && to_ineligibilite_rules.present?
      changes << ProcedureRevisionChange::AddEligibiliteRuleChange
    elsif from_ineligibilite_rules != to_ineligibilite_rules
      changes << ProcedureRevisionChange::UpdateEligibiliteRuleChange
    end
    if ineligibilite_message != new_revision.ineligibilite_message
      changes << ProcedureRevisionChange::UpdateEligibiliteMessageChange
    end
    if ineligibilite_enabled != new_revision.ineligibilite_enabled
      changes << (new_revision.ineligibilite_enabled ? ProcedureRevisionChange::EligibiliteEnabledChange : ProcedureRevisionChange::EligibiliteDisabledChange)
    end
    changes.map { _1.new(self, new_revision) }
  end

  private

  # The ones laid out in another parent, and among the ones staying in theirs,
  # the fewest whose order changed: the others keep their order. A field
  # added or removed moves none of its siblings, and a moved one only moves
  # itself; a header section added or removed still reparents what it folds.
  def moved_stable_ids(kept, from_h, to_h)
    reparented, stayed = kept.partition { from_h[it].parent&.stable_id != to_h[it].parent&.stable_id }

    reordered = stayed
      .group_by { [from_h[it].private?, from_h[it].parent&.stable_id] }
      .values
      .flat_map do |siblings|
        siblings = siblings.sort_by { to_h[it].position }
        in_order = longest_increasing_subsequence(siblings.map { from_h[it].position })
        siblings - siblings.values_at(*in_order)
      end

    reparented + reordered
  end

  # The indexes of one of the longest increasing runs of values, contiguous or not.
  def longest_increasing_subsequence(values)
    # the index of the value ending the best run of each length
    ends = []
    previous = {}

    values.each_with_index do |value, index|
      length = ends.bsearch_index { values[it] >= value } || ends.size
      previous[index] = ends[length - 1] if length > 0
      ends[length] = index
    end

    indexes = []
    index = ends.last
    while index
      indexes.unshift(index)
      index = previous[index]
    end
    indexes
  end

  # Diffs two versions of a type de champ over the attributes it declares in
  # TypeDeChamp#revision_diff_attributes. The keys of the new version drive
  # the comparison: when the type changed, the old version is read as the new
  # type so that both sides expose the same options.
  def compare_type_de_champ(from_type_de_champ, to_type_de_champ, to_revision)
    changes = []

    if from_type_de_champ.type_champ != to_type_de_champ.type_champ
      changes << ProcedureRevisionChange::UpdateChamp.new(from_type_de_champ, :type_champ, from_type_de_champ.type_champ, to_type_de_champ.type_champ)
      from_type_de_champ = from_type_de_champ.becomes_type(to_type_de_champ.type_champ)
    end

    from_values = from_type_de_champ.revision_diff_attributes(self)
    to_values = to_type_de_champ.revision_diff_attributes(to_revision)

    to_values.each do |attribute, to_value|
      from_value = from_values[attribute]
      next if TypeDeChamp::RevisionDiffValue.key_of(from_value) == TypeDeChamp::RevisionDiffValue.key_of(to_value)

      changes << ProcedureRevisionChange::UpdateChamp.new(from_type_de_champ,
        attribute,
        TypeDeChamp::RevisionDiffValue.report_of(from_value),
        TypeDeChamp::RevisionDiffValue.report_of(to_value))
    end

    changes
  end
end
