# frozen_string_literal: true

# How many types de champ a repetition holds: what its card shows of them once
# folded. Streams render it again: its types de champ come and go without its
# card being rendered.
class TypesDeChampEditor::ChildrenCountComponent < ApplicationComponent
  def initialize(repetition:)
    @repetition = repetition
  end

  def id = dom_id(@repetition, :children_count)

  def call
    tag.span(t('.count', count: @repetition.flat_children.size), id:, class: 'type-de-champ-card__count')
  end
end
