# frozen_string_literal: true

# The properties of a type de champ, in the drawer of the editor: what every
# type has (Général), what its type adds (Options) and its condition. The first
# two are one form, saved as it changes.
class TypesDeChampEditor::PropertiesComponent < ApplicationComponent
  attr_reader :type_de_champ, :errors

  # a type de champ of the draft, laid out: it knows what it sits with
  # errors: why an edit of it was refused
  def initialize(type_de_champ:, errors: '')
    @type_de_champ = type_de_champ
    @errors = errors
  end

  private

  delegate :libelle_configurable?, :description_configurable?, :revision, to: :type_de_champ
  delegate :procedure, to: :revision

  def title_id = TypesDeChampEditor::DrawerComponent.title_id

  def type_label
    t(type_de_champ.type_champ, scope: 'activerecord.attributes.type_de_champ.type_champs', app_name: APPLICATION_NAME)
  end

  def form_options
    {
      url: admin_procedure_type_de_champ_path(procedure, type_de_champ.stable_id),
      html: { multipart: true, id: nil, class: 'form type-de-champ-properties__form' },
    }
  end

  def mandatory_configurable?
    type_de_champ.fillable? && !type_de_champ.must_be_mandatory? && !type_de_champ.cannot_be_mandatory?
  end

  def options?
    TypesDeChampEditor::OptionsComponent.options?(type_de_champ) || type_de_champ.referentiel?
  end

  def conditions_component
    Conditions::ChampsConditionsComponent.new(tdc: type_de_champ, upper_tdcs: type_de_champ.condition_source_type_de_champs, procedure:)
  end

  def part_id(name) = dom_id(type_de_champ, "properties_#{name}")
  def heading_id(name) = dom_id(type_de_champ, "properties_#{name}_title")

  def part_options(name)
    {
      id: part_id(name),
      class: 'type-de-champ-properties__part',
      aria: { labelledby: (heading_id(name) unless name == :general) },
      data: { type_de_champ_drawer_target: 'part', part: name },
    }
  end

  def heading_options(name)
    { id: heading_id(name), class: 'fr-h6 fr-mb-2w', tabindex: -1 }
  end
end
