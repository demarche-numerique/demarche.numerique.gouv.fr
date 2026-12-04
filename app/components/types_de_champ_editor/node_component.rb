# frozen_string_literal: true

# A type de champ in the list of what holds it: its card, and the button adding
# a type de champ after it. A header section or a repetition come with the list
# of what they hold, which folds: in the card of a repetition, after the card
# of a header section, which would otherwise box most of the form.
class TypesDeChampEditor::NodeComponent < ApplicationComponent
  attr_reader :type_de_champ

  # a type de champ of the draft, laid out: it knows what it sits with
  # editor_errors: what the draft holds against its types de champ, by stable id
  def initialize(type_de_champ:, focused: false, editor_errors: {})
    @type_de_champ = type_de_champ
    @focused = focused
    @editor_errors = editor_errors
  end

  private

  delegate :revision, to: :type_de_champ

  def holder? = type_de_champ.header_section? || type_de_champ.repetition?

  def html_options
    {
      id: dom_id(type_de_champ, :type_de_champ_editor),
      class: class_names('flex column justify-start fr-mb-5v type-de-champ-item', 'type-header-section': type_de_champ.header_section?),
    }
  end

  # a repetition is a block: the places its types de champ move to are its own
  def children_options
    template = TypesDeChampEditor::SelectChampTemplatePositionComponent.new(block: type_de_champ) if type_de_champ.repetition?

    {
      class: type_de_champ.repetition? ? 'type-de-champ-card__children' : 'type-de-champ-item__children',
      data: {
        controller: class_names('expand', 'select-champ-position-template': template),
        action: 'click@document->expand#reveal',
        select_champ_position_template_template_id_value: template&.block_id,
      }.compact,
    }
  end
end
