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

  validates :position, inclusion: { in: 1..MAX_PER_CHAMP }, allow_nil: true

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
end
