# frozen_string_literal: true

# A value the usager already gave in another of their dossiers, copied so the
# brouillon can offer it without reading champs again.
class ChampSuggestion < ApplicationRecord
  MAX_PER_CHAMP = 3

  # ChampMatching::ComparableValue namespace => subclass
  CLASSES_BY_NAMESPACE = {
    text: 'ChampSuggestions::TextSuggestion',
    date: 'ChampSuggestions::DateSuggestion',
    email: 'ChampSuggestions::EmailSuggestion',
    phone: 'ChampSuggestions::PhoneSuggestion',
  }.freeze

  # The champ classes whose value a suggestion can carry.
  CHAMP_TYPES = ChampMatching::ComparableValue::CHAMP_TYPES.filter_map { |type, namespace| type if CLASSES_BY_NAMESPACE.key?(namespace) }.freeze

  belongs_to :dossier
  belongs_to :source_dossier, class_name: 'Dossier'

  enum :outcome, {
    accepted_kept: 'accepted_kept',
    accepted_edited: 'accepted_edited',
    typed_same: 'typed_same',
    ignored: 'ignored',
  }, prefix: true

  validates :position, inclusion: { in: 1..MAX_PER_CHAMP }, allow_nil: true

  # The source must still be the brouillon owner's own: a change of owner, or a source now
  # for someone else, never shows another person's values.
  scope :displayable, -> {
    where(outcome: nil, validation_errors: nil)
      .joins(:source_dossier).merge(Dossier.visible_by_user).where(dossiers: { for_tiers: false })
      .joins('INNER JOIN dossiers owner_dossiers ON owner_dossiers.id = champ_suggestions.dossier_id')
      .where('owner_dossiers.user_id = dossiers.user_id')
  }

  # After an owner change (transfer, account merge, recovery, a dossier now for someone else), as the
  # target and as the source: the copied values go, and a brouillon builds again for its new owner.
  # What a build running meanwhile copies from them is hidden by `displayable`.
  def self.purge_for(dossier_ids)
    where(dossier_id: dossier_ids).or(where(source_dossier_id: dossier_ids)).delete_all
    Dossier.where(id: dossier_ids).update_all(champ_suggestions_built_at: nil)
  end

  # The comparison namespace of a champ of this type, nil when no suggestion fits it.
  def self.namespace_for(type_champ)
    namespace = ChampMatching::ComparableValue::COMPARISON_NAMESPACES[type_champ]
    namespace if CLASSES_BY_NAMESPACE.key?(namespace)
  end

  def self.class_for(namespace) = CLASSES_BY_NAMESPACE.fetch(namespace).constantize

  # The champ attributes the form would send, or nil when the value does not carry over to the target type.
  def self.payload_from(value, **context)
    return if value.blank?

    converted = convert(value, **context)
    { 'value' => converted } if converted
  end

  # The value to fill the target with, nil to discard it.
  def self.convert(value, **) = value

  # Two values the matching deems equal are one suggestion, and a deposited one equal to it keeps it.
  def self.comparison_key(type_champ, value)
    ChampMatching::ComparableValue.call(namespace: ChampMatching::ComparableValue::COMPARISON_NAMESPACES.fetch(type_champ), value:)
  end

  def value = payload.fetch('value')

  def accepted? = accepted_at.present?

  def label = value

  # The type may have changed on a rebase since the suggestion was built.
  def applicable_to?(type_de_champ) = type_champ == type_de_champ.type_champ
end
