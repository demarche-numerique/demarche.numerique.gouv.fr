# frozen_string_literal: true

class TypesDeChampEditor::BlockComponent < ApplicationComponent
  # block: the revision, or a repetition and what it holds
  # editor_errors: what the draft holds against its types de champ, by stable id
  def initialize(block:, type_de_champs:, editor_errors: {})
    @block = block
    @type_de_champs = type_de_champs
    @editor_errors = editor_errors
  end

  private

  def block_id
    dom_id(@block, :types_de_champ_editor_block)
  end
end
