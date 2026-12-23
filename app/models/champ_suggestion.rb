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

  # => { 'attributes' => { … } }, or nil when the value does not carry over to the target type
  def self.source_payload_from(value:, **context)
    return if value.blank?

    converted = convert(value, **context)
    { 'attributes' => { 'value' => converted } } if converted
  end

  # The value to fill the target with, nil to discard it.
  def self.convert(value, **) = value

  def label = attributes_for['value']

  # Stored as the form would send them: replayed by DossierEditConcern#update_champ_and_compute_errors.
  def attributes_for = source_payload.fetch('attributes')

  # The type may have changed on a rebase since the suggestion was built.
  def applicable_to?(type_de_champ) = type_champ == type_de_champ.type_champ
end
