# frozen_string_literal: true

# The list of what the form, the annotations, a header section or a repetition
# directly hold.
class TypesDeChampEditor::BlockComponent < ApplicationComponent
  # block: the revision, a header section or a repetition
  # type_de_champs: what it holds
  # editor_errors: what the draft holds against its types de champ, by stable id
  def initialize(block:, type_de_champs:, editor_errors: {})
    @block = block
    @type_de_champs = type_de_champs
    @editor_errors = editor_errors
  end

  private

  def block_id = dom_id(@block, :types_de_champ_editor_block)
end
