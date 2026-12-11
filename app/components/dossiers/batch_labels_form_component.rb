# frozen_string_literal: true

class Dossiers::BatchLabelsFormComponent < ApplicationComponent
  FORM_ID = 'batch-labels-form'

  def initialize(procedure:, selection:, dossier_ids:)
    @procedure = procedure
    @selection = selection
    @dossier_ids = dossier_ids
  end

  private

  attr_reader :procedure, :selection

  def dossier_ids_value
    @dossier_ids.join(',')
  end

  def title
    t('.title', count: selection.dossiers_count)
  end

  def rows
    procedure.labels.map do |label|
      state = selection.state_for(label)

      {
        label:,
        id: "batch-labels-label-#{label.id}",
        checked: state == :checked,
        mixed: state == :mixed,
        tag_class: "fr-label fr-tag fr-tag--sm fr-tag--#{Label.class_name(label.color)}",
        data: { batch_labels_target: 'checkbox', action: 'change->batch-labels#touch', mixed: (true if state == :mixed) }.compact,
      }
    end
  end

  def admins_link
    link_to(t('.contact_link'), helpers.administrateurs_instructeur_procedure_path(procedure), class: 'fr-link fr-link--sm', **helpers.new_tab_link_attributes(t('.contact_link')))
  end
end
