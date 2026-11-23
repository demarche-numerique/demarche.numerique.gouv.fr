# frozen_string_literal: true

# How many types de champ a header section or a repetition holds, the ones of
# its header sections included: what its card shows of them once folded.
# Streams render it again: its types de champ come and go without its card
# being rendered.
class TypesDeChampEditor::ChildrenCountComponent < ApplicationComponent
  def initialize(holder:)
    @holder = holder
  end

  # everything the block of a type de champ lists under it: what a repetition
  # holds is another block
  def self.held(type_de_champ)
    type_de_champ.children.flat_map { [it, *(it.header_section? ? held(it) : [])] }
  end

  def id = dom_id(@holder, :children_count)

  def call
    tag.span(t('.count', count: self.class.held(@holder).size), id:, class: 'type-de-champ-card__count')
  end
end
