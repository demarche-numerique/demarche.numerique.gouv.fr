# frozen_string_literal: true

# The button adding a type de champ to a place of the draft. It opens the menu
# of the types the editor holds once (AddChampMenuComponent), which submits
# its form with the one picked.
class TypesDeChampEditor::AddChampButtonComponent < ApplicationComponent
  # after a type de champ, or first of a parent: a header section, a repetition,
  # or none for the form and the annotations
  def initialize(revision:, parent: nil, is_annotation: false, after: nil)
    @revision = revision
    @parent = after ? after.parent : parent
    @is_annotation = is_annotation
    @after = after
  end

  private

  def collapsed? = @after.present? || @parent.present?

  def annotations?
    @is_annotation
  end

  def procedure
    @revision.procedure
  end

  def button_options
    {
      type: 'button',
      class: 'fr-btn fr-btn--secondary fr-btn--sm fr-btn--icon-left fr-icon-add-line',
      aria: { haspopup: 'menu', expanded: false },
      data: {
        dropdown_menu: TypesDeChampEditor::AddChampMenuComponent::ID,
        # what the menu leaves out there: what a repetition does not hold
        dropdown_menu_hidden: (not_in_repetition.join(' ') if in_repetition?),
      }.compact,
    }
  end

  def section_button_options
    {
      type: 'submit',
      class: 'fr-btn fr-btn--tertiary fr-btn--sm fr-btn--icon-left fr-icon-add-line',
      disabled: !section_fits?,
    }
  end

  # what the request tells of the place, the libellé of an annotation, and the
  # type the menu fills in
  def fields
    {
      libelle: (t('.annotation_libelle') if annotations?),
      private: (true if annotations?),
      parent_stable_id: (@parent&.stable_id if !@after),
      after_stable_id: @after&.stable_id,
    }.compact.merge(type_champ: nil)
  end

  def not_in_repetition
    TypeDeChamp.type_champ_classes.reject(&:allowed_in_repetition?).map(&:menu_value).uniq
  end

  def in_repetition?
    @parent.present? && (@parent.repetition? || @parent.in_repetition?)
  end

  def section_fits?
    @parent.nil? || @parent.repetition? || @parent.block_level < RevisionEditConcern::MAX_SECTION_LEVEL
  end
end
