# frozen_string_literal: true

# The menu of the types a button of the editor adds (AddChampButtonComponent),
# with its search. One for the whole editor: it opens under the button pressed,
# which says what its place does not take.
class TypesDeChampEditor::AddChampMenuComponent < ApplicationComponent
  # what its buttons name
  ID = 'type-de-champ-add-menu'

  def initialize(procedure:, is_annotation:)
    @procedure = procedure
    @is_annotation = is_annotation
  end

  private

  def props
    {
      id: ID,
      sections: selector.sections(types),
      name: 'type_de_champ[type_champ]',
      searchLabel: t('.search_label'),
      searchPlaceholder: t('.search_placeholder'),
      emptyLabel: t('.empty'),
    }
  end

  def types
    @types ||= selector.available_types(procedure: @procedure, private: @is_annotation, repetition: false)
      .reject { it == TypesDeChamp::HeaderSectionTypeDeChamp }
  end

  def selector = TypesDeChampEditor::TypeDeChampSelectorComponent
end
