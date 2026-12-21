# frozen_string_literal: true

class TypesDeChampEditor::EditorComponent < ApplicationComponent
  def initialize(revision:, is_annotation: false)
    @revision = revision
    @is_annotation = is_annotation
  end

  private

  def annotations?
    @is_annotation
  end

  def root_options
    {
      id: dom_id(@revision, :types_de_champ_editor),
      class: 'fr-pb-12w types-de-champ-editor-root',
      data: { turbo: 'true', controller: 'type-de-champ-drawer' },
    }
  end

  # the top of the tree: a header section and a repetition list what they hold
  def type_de_champs
    if annotations?
      @revision.private_type_de_champs
    else
      @revision.public_type_de_champs
    end
  end

  def select_template
    TypesDeChampEditor::SelectChampTemplatePositionComponent.new(block: @revision, is_annotation: annotations?)
  end

  def errors_summary
    @errors_summary ||= Procedure::ErrorsSummary.new(procedure: @revision.procedure, validation_context:)
  end

  def validation_context
    if annotations?
      :private_type_de_champs_editor
    else
      :public_type_de_champs_editor
    end
  end
end
