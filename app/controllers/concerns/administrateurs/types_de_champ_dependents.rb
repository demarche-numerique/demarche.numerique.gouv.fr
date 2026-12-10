# frozen_string_literal: true

# The cards a stream renders again once a type de champ was created, edited or
# removed: the ones that show something of it.
#
# What a card shows of the others:
# - its number, and whether it is the first or the last of its block: the
#   types-de-champ-positions controller sets them in the browser;
# - for a header section, the levels it may take: the header sections above it
#   in its block (HeaderSectionComponent);
# - its condition: the champs it cites, and the ones their own conditions cite
#   in turn (Logic::Solver): label, operators and values of a row, errors;
# - whether it offers a condition at all: a champ it may cite above it;
# - the referentiel prefilling it, or the champs it prefills;
# - for a date, whether another one prefills from FranceConnect.
#
# The list of targets of a row lists every champ above it, but on the public
# side in champ_value mode, where the editor fills it in from one template
# (Conditions::ChampsConditionsComponent): anywhere else, a change shows on
# every card below, which are all rendered again.
module Administrateurs::TypesDeChampDependents
  extend ActiveSupport::Concern

  # What the cards of the others show of a type de champ, read before an edit.
  # attributes: all but its wording, which the others show its libelle only of.
  # source_above: whether a champ above it may be cited, read while it still
  # has its place in the draft (once removed, it finds none).
  Shown = Data.define(:libelle, :attributes, :header_section, :source, :source_above, :prefilled_stable_ids, :prefilled_by_stable_id, :france_connect, :champ_value_mode)

  WORDING = ['libelle', 'description', 'mandatory'].freeze

  private

  def shown(type_de_champ)
    Shown.new(
      libelle: type_de_champ.libelle,
      attributes: type_de_champ.attributes.except('id', 'created_at', 'updated_at', *WORDING).deep_dup,
      header_section: type_de_champ.header_section?,
      source: type_de_champ.conditionable?,
      source_above: type_de_champ.condition_source_type_de_champs.any?(&:conditionable?),
      prefilled_stable_ids: type_de_champ.referentiel? ? type_de_champ.referentiel_mapping_prefillable_stable_ids.map(&:to_i) : [],
      prefilled_by_stable_id: type_de_champ.prefilled_by_type_de_champ&.stable_id,
      france_connect: type_de_champ.date? && type_de_champ.prefill_with_france_connect_information?,
      champ_value_mode: champ_value_mode?
    )
  end

  # Champ_value mode for sure, from the conditions of the draft: the routing
  # rules may set it as well (Procedure#champ_value_in_condition?, which
  # remembers its answer from before the edit), every card below then being
  # rendered again.
  def champ_value_mode? = draft.champ_value_in_condition?

  # the ones below a created type de champ that show it
  def created_dependents(type_de_champ)
    following = siblings_starting_at(type_de_champ, 1)
    after = shown(type_de_champ)
    return following if !rows_from_template?(type_de_champ, after)

    dependents(type_de_champ, nil, after, following:)
  end

  # an edited type de champ, and the ones that show it
  def updated_cards(type_de_champ, before)
    after = shown(type_de_champ)
    following = siblings_starting_at(type_de_champ, 1)
    return [type_de_champ, *following] if !rows_from_template?(type_de_champ, before, after)
    return [type_de_champ, *reworded_dependents(type_de_champ, before)] if before.attributes == after.attributes

    [type_de_champ, *dependents(type_de_champ, before, after, following:)]
  end

  # the ones that showed a removed type de champ, given the ones that followed it
  def removed_dependents(type_de_champ, before, following)
    return draft.type_de_champs.filter { it.private? == type_de_champ.private? } if before.france_connect
    return following if !rows_from_template?(type_de_champ, before, before.with(champ_value_mode: champ_value_mode?))

    dependents(type_de_champ, before, nil, following:)
  end

  def rows_from_template?(type_de_champ, *shown)
    type_de_champ.public? &&
      shown.all?(&:champ_value_mode) &&
      !@procedure.feature_enabled?(:annotation_condition_champs_public)
  end

  def dependents(type_de_champ, before, after, following:)
    shown = [before, after].compact
    cards = []

    cards += following.filter(&:header_section?) if shown.any?(&:header_section)
    cards += cards_without_source(shown.first, following) if before&.source.present? != after&.source.present?
    cards += citing(type_de_champ) if before.present?
    cards += prefill_cards(shown)

    without_nested(cards, type_de_champ)
  end

  # Its wording only changed. A list of targets shows the new libelle once the
  # template comes with it (condition-targets-libelles controller); a card
  # names it in its errors, and in what a referentiel prefills.
  def reworded_dependents(type_de_champ, before)
    return [] if before.libelle == type_de_champ.libelle

    naming = citing(type_de_champ).filter do |card|
      Logic.errors(card.condition, card.condition_source_type_de_champs).any? { it.is_a?(Hash) && it[:stable_id] == type_de_champ.stable_id }
    end

    without_nested(naming + prefill_cards([before, shown(type_de_champ)]), type_de_champ)
  end

  # The ones below that offer « Logique conditionnelle » only when it may be
  # cited, no other champ above them to cite: from the one below it down to
  # the first one that may be cited, within repetitions as well.
  def cards_without_source(shown, following)
    return [] if shown.source_above

    without_source_from(following)
  end

  def without_source_from(type_de_champs)
    cards = []
    type_de_champs.each do |tdc|
      cards << tdc if tdc.condition.nil?
      cards += without_source_from(tdc.flat_children) if tdc.repetition?
      break if tdc.conditionable?
    end
    cards
  end

  # The ones whose condition cites it, or cites one that does, and so on: the
  # solver reads the conditions of the champs a condition cites.
  def citing(type_de_champ)
    citing_by_stable_id = Hash.new { |hash, stable_id| hash[stable_id] = [] }
    draft.type_de_champs.each do |tdc|
      tdc.condition&.sources&.uniq&.each { citing_by_stable_id[it] << tdc }
    end

    found = {}
    stable_ids = [type_de_champ.stable_id]
    while (stable_id = stable_ids.shift)
      citing_by_stable_id[stable_id].each do |tdc|
        next if found.key?(tdc.stable_id)

        found[tdc.stable_id] = tdc
        stable_ids << tdc.stable_id
      end
    end
    found.values
  end

  # the champs a referentiel prefills, and the referentiel prefilling one
  def prefill_cards(shown)
    type_de_champs_for(shown.flat_map(&:prefilled_stable_ids) + shown.filter_map(&:prefilled_by_stable_id))
  end

  # Of its side of the form, itself aside, a card held by a repetition going
  # with the repetition when that one is rendered as well.
  def without_nested(cards, type_de_champ)
    cards = cards
      .filter { it.private? == type_de_champ.private? && it.stable_id != type_de_champ.stable_id }
      .uniq(&:stable_id)
    stable_ids = cards.to_set(&:stable_id)

    cards.reject { it.in_repetition? && stable_ids.include?(it.enclosing_repetition.stable_id) }
  end
end
