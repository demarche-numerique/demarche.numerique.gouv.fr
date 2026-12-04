# frozen_string_literal: true

class EditableChamp::SuggestionsComponent < ApplicationComponent
  def initialize(champ:)
    @champ = champ
  end

  # Cheapest checks first: the block gives the current user, read only for a dossier under the flag.
  def self.displayed?(champ)
    return false if champ.private? || champ.in_repetition?

    dossier = champ.dossier
    dossier.brouillon? && !dossier.for_tiers? && dossier.procedure.feature_enabled?(:champ_matching) &&
      dossier.user.present? && yield == dossier.user && dossier.champ_suggestions_for(champ.type_de_champ).any?
  end

  def render? = self.class.displayed?(@champ) { current_user }

  def suggestions = dossier.champ_suggestions_for(@champ.type_de_champ)

  def title_id = "#{@champ.focusable_input_id}-suggestions-title"

  def accept_path(suggestion)
    accept_champ_suggestion_dossier_path(dossier, public_id: @champ.public_id, suggestion_id: suggestion.id)
  end

  private

  def dossier = @champ.dossier
end
