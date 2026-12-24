# frozen_string_literal: true

class TypeDeChampMatch < ApplicationRecord
  Side = Data.define(:stable_id, :partner_stable_id, :partner_procedure_id)

  WILSON_Z = 1.96
  MIN_SCORE = ENV.fetch('CHAMP_MATCHING_MIN_SCORE') { 0.5 }.to_f

  # Some namespaces tell usagers apart better than others: CHAMP_MATCHING_MIN_SCORE_<NAMESPACE>
  # sets the bar of one, MIN_SCORE stands for the ones left unset.
  MIN_SCORES = ChampMatching::ComparableValue::COMPARISON_NAMESPACES.values.uniq.index_with do |namespace|
    ENV.fetch("CHAMP_MATCHING_MIN_SCORE_#{namespace.upcase}") { MIN_SCORE }.to_f
  end.freeze

  # The same lower bound as #score, so a scope and a record never disagree.
  SCORE_SQL = begin
    z2 = WILSON_Z**2
    n = 'NULLIF(common_users_count, 0)::float'
    p = "(matching_users_count::float / #{n})"

    "((#{p} + #{z2} / (2 * #{n}) - #{WILSON_Z} * sqrt(#{p} * (1 - #{p}) / #{n} + #{z2} / (4 * #{n} * #{n}))) / (1 + #{z2} / #{n}))"
  end.freeze

  belongs_to :procedure_user_overlap,
             primary_key: [:left_procedure_id, :right_procedure_id],
             foreign_key: [:left_procedure_id, :right_procedure_id],
             inverse_of: :type_de_champ_matches

  scope :within, -> (procedure_ids) { where(left_procedure_id: procedure_ids, right_procedure_id: procedure_ids) }
  # The matches of a procedure with its partners, whichever side each is stored on;
  # both orientations are served by the (left_procedure_id, right_procedure_id) index.
  scope :pairing, -> (procedure_id, partner_ids) {
    where(left_procedure_id: procedure_id, right_procedure_id: partner_ids)
      .or(where(left_procedure_id: partner_ids, right_procedure_id: procedure_id))
  }
  scope :by_score, -> { order(Arel.sql("#{SCORE_SQL} DESC")) }

  # Lower bound of the Wilson interval: the most pessimistic ratio the
  # observation supports. It separates a 2/2 from a 500/500, which the ratio
  # alone reads as the same 1.0.
  def score
    return 0.0 if common_users_count.zero?

    ratio = matching_users_count.fdiv(common_users_count)
    z2 = WILSON_Z**2
    centre = ratio + z2 / (2.0 * common_users_count)
    margin = WILSON_Z * Math.sqrt(ratio * (1 - ratio) / common_users_count + z2 / (4.0 * common_users_count**2))

    (centre - margin) / (1 + z2 / common_users_count)
  end

  def self.min_score(namespace) = MIN_SCORES.fetch(namespace, MIN_SCORE)

  def confirmed?(namespace) = score >= self.class.min_score(namespace)

  # A match is stored once per pair, left and right in id order: its champ on the side of
  # procedure_id, and the champ of the partner procedure it is matched with.
  def seen_from(procedure_id)
    if left_procedure_id == procedure_id
      Side.new(stable_id: left_stable_id, partner_stable_id: right_stable_id, partner_procedure_id: right_procedure_id)
    else
      Side.new(stable_id: right_stable_id, partner_stable_id: left_stable_id, partner_procedure_id: left_procedure_id)
    end
  end
end
