# frozen_string_literal: true

class EditableChamp::ChampLabelComponent < ApplicationComponent
  include ApplicationHelper
  include Dsfr::InputErrorable
  include ChampAriaLabelledbyHelper
  include ChampHintsHelper

  attr_reader :attribute

  def initialize(form:, champ:, seen_at: nil, row_number: nil)
    @form, @champ, @seen_at, @row_number = form, champ, seen_at, row_number
    @attribute = :value
  end

  # Single source of truth for the description block rendered under @champ.describedby_id.
  def describedby_present?
    return false if !@champ.html_label? && !@champ.legend_label?

    @champ.description.present? || expression_reguliere_indications.present? || referentiel_hint.present? || hints_for_champ.any?
  end

  def expression_reguliere_indications
    @champ.type_de_champ.expression_reguliere_indications if @champ.formatted? && @champ.type_de_champ.formatted_advanced?
  end

  def referentiel_hint
    @champ.type_de_champ.referentiel&.hint if @champ.type_de_champ.referentiel?
  end

  def hints_for_champ
    @hints_for_champ ||= begin
      hints = []

      if hint_renderable?
        hints << if @champ.date? || @champ.datetime?
          { text: hint, controller: 'date-input-hint', id: "#{@champ.html_id}-format-hint" }
        else
          { text: hint, controller: nil }
        end
      end

      extra_hints =
        if @champ.dossier_link?
          dossier_link_hints
        elsif @champ.carte?
          carte_hints
        else
          constraint_hints(@champ)
        end

      extra_hints.each do |text|
        hints << { text:, controller: nil }
      end

      hints
    end
  end

  private

  # The dossier_link hint depends on its actual input mode: a select prompt when the
  # user picks among their dossiers, the free-text format otherwise.
  def dossier_link_hints
    key = @champ.selectable? ? :select : :free
    [I18n.t("activerecord.attributes.champs/dossier_link_champ.hints.#{key}", application_name: APPLICATION_NAME)]
  end

  def carte_hints
    label = I18n.t("activerecord.attributes.champs/carte_champ.hints.help_link")
    link = link_to(label, DOC_CARTOGRAPHIE_URL, **external_link_attributes(label))
    [ActiveSupport::HtmlSafeTranslation.translate("activerecord.attributes.champs/carte_champ.hints.help_html", link:)]
  end
end
