# frozen_string_literal: true

# A value the usager already gave in another of their dossiers, copied so the
# brouillon can offer it without reading champs again.
class ChampSuggestion < ApplicationRecord
  MAX_PER_CHAMP = 3

  belongs_to :dossier
  belongs_to :source_dossier, class_name: 'Dossier'

  validates :position, inclusion: { in: 1..MAX_PER_CHAMP }, allow_nil: true
end
