# frozen_string_literal: true

class EditableChamp::SuggestionsComponent < ApplicationComponent
  include ChampAriaLabelledbyHelper

  def initialize(champ:)
    @champ = champ
  end

  # The block gives the current user: called last, a champ without suggestion (e.g. a fieldset
  # asked for its aria before render, where the controller is not reachable yet) never reads it.
  def self.displayed?(champ)
    return false if champ.private? || champ.in_repetition?

    dossier = champ.dossier
    dossier.champ_suggestions_enabled? && dossier.champ_suggestions_for(champ.type_de_champ).any? &&
      dossier.user_id.present? && yield&.id == dossier.user_id
  end

  def render? = self.class.displayed?(@champ) { current_user }

  def suggestions = dossier.champ_suggestions_for(@champ.type_de_champ)

  def self.zone_id(champ) = "#{champ.focusable_input_id}-suggestions"

  def title_id = "#{self.class.zone_id(@champ)}-title"

  def accept_path(suggestion)
    accept_champ_suggestion_dossier_path(dossier, public_id: @champ.public_id, suggestion_id: suggestion.id)
  end

  private

  def dossier = @champ.dossier
end
