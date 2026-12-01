# frozen_string_literal: true

class TypesDeChampEditor::HeaderSectionComponent < ApplicationComponent
  MAX_LEVEL = 3

  def initialize(form:, type_de_champ:)
    @form = form
    @tdc = type_de_champ
    # a header is only compared to its preceding siblings
    @upper_tdcs = type_de_champ.flat_siblings.take_while { it != type_de_champ }
  end

  def header_section_options_for_select
    closest_level = @upper_tdcs.reverse.find(&:header_section?)&.level_in_block || 0
    next_level = [closest_level + 1, MAX_LEVEL].min

    options_for_select((1..next_level).map(&method(:option_for_level)), selected: @tdc.level_in_block)
  end

  private

  def option_for_level(level)
    [translate(".select_option", level: level), level]
  end
end
