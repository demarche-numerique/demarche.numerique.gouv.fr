# frozen_string_literal: true

# The place to move a type de champ to. Its options come from the template of
# its block when it takes the focus (SelectChampTemplatePositionComponent): the
# places it may take, by what it is and holds.
class TypesDeChampEditor::SelectChampPositionComponent < ApplicationComponent
  def initialize(type_de_champ:)
    @type_de_champ = type_de_champ
  end

  # its own line in the list of places, disabled there
  def place = "after:#{@type_de_champ.stable_id}"

  def options
    [[t(".move_after.#{moved}"), place]]
  end

  def describedby_id
    dom_id(@type_de_champ, :move_to_place)
  end

  private

  # what the select says it moves: a section, a block, or a field
  def moved
    if @type_de_champ.header_section?
      :header_section
    elsif @type_de_champ.repetition?
      :repetition
    else
      :champ
    end
  end

  def select_data
    {
      select_champ_position_template_target: 'select',
      selected: place,
      stable_id: @type_de_champ.stable_id,
      kind: @type_de_champ.header_section? ? 'section' : 'champ',
      height: section_height(@type_de_champ),
      current: current_place,
    }
  end

  # where it sits already
  def current_place
    previous_sibling, parent = @type_de_champ.previous_sibling, @type_de_champ.parent

    if previous_sibling
      "after:#{previous_sibling.stable_id}"
    elsif parent&.header_section?
      "first:#{parent.stable_id}"
    else
      'first'
    end
  end

  # the levels of header sections it brings along
  def section_height(type_de_champ)
    return 0 if !type_de_champ.header_section?

    1 + type_de_champ.children.map { section_height(it) }.max.to_i
  end
end
