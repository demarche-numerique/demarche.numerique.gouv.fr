# frozen_string_literal: true

# The conditions a type de champ is displayed under without carrying them: the
# ones of what holds it. Each links to where it is edited.
class TypesDeChampEditor::InheritedConditionsComponent < ApplicationComponent
  # a type de champ of the draft, laid out
  def initialize(type_de_champ:)
    @type_de_champ = type_de_champ
  end

  def render? = conditioned_parents.any?

  private

  delegate :revision, to: :@type_de_champ
  delegate :procedure, to: :revision

  # outermost first
  def conditioned_parents
    @conditioned_parents ||= hiding_parents.filter(&:condition?)
  end

  # As Champ#visible? reads them: the repetition holding it and, on a procedure
  # that has the condition of a header section apply to its whole section
  # (section_conditions_enabled), the header sections.
  def hiding_parents
    if procedure.section_conditions_enabled?
      @type_de_champ.ancestors
    else
      [@type_de_champ.enclosing_repetition].compact
    end
  end

  # what it holds also shows with them (TypeDeChamp#alternate_headings)
  def alternate_headings(parent)
    procedure.section_conditions_enabled? ? parent.alternate_headings : []
  end

  def type_label(parent)
    t(parent.type_champ, scope: 'activerecord.attributes.type_de_champ.type_champs')
  end

  def condition_text(parent) = parent.condition.to_s(revision.type_de_champs)

  # The drawer shows the condition of the parent in place of this one
  # (type-de-champ-drawer#show). _top: opened elsewhere, it is a page.
  def condition_link(parent)
    link_to parent.libelle, helpers.type_de_champ_properties_path(procedure, parent, tab: :condition),
      class: 'fr-link', data: { turbo_frame: '_top', action: 'type-de-champ-drawer#show' }
  end
end
