# frozen_string_literal: true

# The places of a block (the form, the annotations, or what a repetition holds)
# a type de champ may move to: first of the block or of one of its header
# sections, or after another type de champ, in the list of what holds it.
# Listed once per block, in document order: the select of a type de champ
# copies the ones it may take (SelectChampPositionComponent).
class TypesDeChampEditor::SelectChampTemplatePositionComponent < ApplicationComponent
  # a libellé can run over lines, a place is one line of a menu
  MAX_LIBELLE_LENGTH = 50

  # block: the revision or a repetition
  def initialize(block:, is_annotation: false)
    @block = block
    @is_annotation = is_annotation
  end

  def block_id
    dom_id(@block, :types_de_champ_editor_select_champ_template)
  end

  private

  # what the block directly holds
  def top
    if @block.is_a?(TypeDeChamp)
      @block.children
    else
      @is_annotation ? @block.private_type_de_champs : @block.public_type_de_champs
    end
  end

  # [label, place, what the select of a type de champ reads to take it or not]
  # within: the stable ids the place is within, a type de champ does not move
  # within itself. kind: what moves after it. room: the levels of header
  # sections that fit there.
  def places
    room = RevisionEditConcern::MAX_SECTION_LEVEL

    [[t('.first'), 'first', { within: '', kind: 'first', room: }], *top.flat_map { places_of(it, [], room) }]
  end

  def places_of(type_de_champ, within, room)
    stable_id = type_de_champ.stable_id
    inside = [*within, stable_id]
    libelle, number = libelle(type_de_champ), next_number
    after = [t('.after', libelle:, number:), "after:#{stable_id}", { within: inside.join(' '), kind: type_de_champ.header_section? ? 'section' : 'champ', room: }]

    if type_de_champ.header_section?
      first = [t('.first_of', libelle:, number:), "first:#{stable_id}", { within: inside.join(' '), kind: 'first', room: room - 1 }]

      [after, first, *type_de_champ.children.flat_map { places_of(it, inside, room - 1) }]
    else
      [after]
    end
  end

  # a header section under the number the form gives it
  def libelle(type_de_champ)
    libelle = type_de_champ.header_section? ? type_de_champ.numbered_libelle : type_de_champ.libelle

    libelle.to_s.truncate(MAX_LIBELLE_LENGTH, separator: ' ', omission: '…')
  end

  # as the cards are numbered: in document order
  def next_number
    @number = @number.to_i + 1
  end
end
