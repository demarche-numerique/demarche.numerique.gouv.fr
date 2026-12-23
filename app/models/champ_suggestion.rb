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

  # Champ class name => type_champ, for the types a suggestion can carry.
  TYPE_CHAMP_BY_CHAMP_CLASS = ChampMatching::ComparableValue::COMPARISON_NAMESPACES
    .filter_map { |type_champ, namespace| type_champ if CLASSES_BY_NAMESPACE.key?(namespace) }
    .index_by { TypeDeChamp.type_champ_to_champ_class_name(it) }
    .freeze

  belongs_to :dossier
  belongs_to :source_dossier, class_name: 'Dossier'

  enum :state, { suggested: 'suggested', accepted: 'accepted' }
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

  # Rows where one of the dossiers is the target or the source.
  def self.purge_for(dossier_ids) = where(dossier_id: dossier_ids).or(where(source_dossier_id: dossier_ids)).delete_all

  def self.suggestable?(namespace) = CLASSES_BY_NAMESPACE.key?(namespace)

  def self.class_for(namespace) = CLASSES_BY_NAMESPACE.fetch(namespace).constantize

  # The champ attributes the form would send, or nil when the value does not carry over to the target type.
  def self.payload_from(value, **context)
    return if value.blank?

    converted = convert(value, **context)
    { 'value' => converted } if converted
  end

  # The value to fill the target with, nil to discard it.
  def self.convert(value, **) = value

  def value = payload.fetch('value')

  def label = value

  # The type may have changed on a rebase since the suggestion was built.
  def applicable_to?(type_de_champ) = type_champ == type_de_champ.type_champ
end
