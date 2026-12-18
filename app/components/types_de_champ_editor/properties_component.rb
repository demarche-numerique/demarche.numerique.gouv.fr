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

  # no tab without a panel: what its type adds, a referentiel being set up there
  def options?
    TypesDeChampEditor::OptionsComponent.options?(type_de_champ) || type_de_champ.referentiel?
  end

  def conditions_component
    Conditions::ChampsConditionsComponent.new(tdc: type_de_champ, upper_tdcs: type_de_champ.condition_source_type_de_champs, procedure:)
  end

  def tab_id(name) = dom_id(type_de_champ, "properties_tab_#{name}")
  def panel_id(name) = dom_id(type_de_champ, "properties_panel_#{name}")

  def tab_options(name, selected: false)
    {
      type: 'button',
      id: tab_id(name),
      class: 'fr-tabs__tab',
      tabindex: selected ? 0 : -1,
      role: 'tab',
      aria: { selected: selected.to_s, controls: panel_id(name) },
      # as DSFR has it once rendered again: a morph would keep the selection, not the tabindex
      data: { type_de_champ_drawer_target: 'tab', tab: name, turbo_force: :browser },
    }
  end

  def panel_options(name, selected: false)
    {
      id: panel_id(name),
      class: class_names('fr-tabs__panel', 'fr-tabs__panel--selected': selected),
      role: 'tabpanel',
      tabindex: 0,
      aria: { labelledby: tab_id(name) },
    }
  end
end
