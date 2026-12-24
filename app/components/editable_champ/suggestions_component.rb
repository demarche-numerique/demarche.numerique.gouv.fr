# frozen_string_literal: true

class EditableChamp::SuggestionsComponent < ApplicationComponent
  include ChampAriaLabelledbyHelper

  def initialize(champ:)
    @champ = champ
  end

  # Only the owner of the brouillon sees their own values: an invited usager never does.
  def self.displayed?(champ)
    return false if champ.private? || champ.in_repetition? || ChampSuggestion.namespace_for(champ.type_champ).nil?

    dossier = champ.dossier
    Current.user.present? && Current.user.id == dossier.user_id && dossier.champ_suggestions_for(champ.type_de_champ).any?
  end

  def render? = self.class.displayed?(@champ)

  def suggestions = dossier.champ_suggestions_for(@champ.type_de_champ)

  def zone_id = "#{@champ.focusable_input_id}-suggestions"

  def title_id = "#{zone_id}-title"

  def accept_path(suggestion)
    accept_champ_suggestion_dossier_path(dossier, public_id: @champ.public_id, suggestion_id: suggestion.id, validate: true)
  end

  private

  def dossier = @champ.dossier
end
