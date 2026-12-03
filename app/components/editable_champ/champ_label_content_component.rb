# frozen_string_literal: true

class EditableChamp::ChampLabelContentComponent < ApplicationComponent
  include ApplicationHelper
  include Dsfr::InputErrorable
  include ChampAriaLabelledbyHelper
  include ChampHintsHelper

  attr_reader :attribute

  def initialize(form:, champ:, seen_at: nil, row_number: nil)
    @form, @champ, @seen_at, @row_number = form, champ, seen_at, row_number
    @attribute = :value
  end

  def render_libelle?
    !@champ.france_connect?
  end

  def highlight_if_unseen_class
    if highlight?
      'highlighted'
    end
  end

  def highlight?
    @champ.value_updated_at.present? && @seen_at&.<(@champ.value_updated_at)
  end

  def rebased?
    return false if @champ.rebased_at.blank?
    return false if @champ.rebased_at <= (@seen_at || @champ.value_updated_at)
    return false if !current_user.owns_or_invite?(@champ.dossier)
    return false if @champ.dossier.for_procedure_preview?

    true
  end

  def hints_for_champ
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

  private

  # The dossier_link hint depends on its actual input mode: a select prompt when the
  # user picks among their dossiers, the free-text format otherwise.
  def dossier_link_hints
    key = @champ.selectable? ? :select : :free
    [I18n.t("activerecord.attributes.champs/dossier_link_champ.hints.#{key}", application_name: APPLICATION_NAME)]
  end

  def carte_hints
    label = I18n.t("activerecord.attributes.champs/carte_champ.hints.help_link")
    link = link_to(label, "https://doc.demarches-simplifiees.fr/pour-aller-plus-loin/cartographie", **external_link_attributes(label))
    [ActiveSupport::HtmlSafeTranslation.translate("activerecord.attributes.champs/carte_champ.hints.help_html", link:)]
  end
end
